BEGIN;
SET LOCAL search_path = pg_catalog;

CREATE DOMAIN project.person_name AS varchar(50)
    CONSTRAINT person_name_trimmed CHECK (VALUE = btrim(VALUE) AND length(VALUE) > 0)
    CONSTRAINT person_name_visible CHECK (VALUE COLLATE "C" !~ U&'^[[:space:]\0085\00A0\1680\2000-\200A\2028\2029\202F\205F\3000]*$');
COMMENT ON DOMAIN project.person_name IS 'Фамилия, имя или отчество: непустая строка до 50 символов';

CREATE DOMAIN project.short_text AS varchar(255)
    CONSTRAINT short_text_trimmed CHECK (VALUE = btrim(VALUE) AND length(VALUE) > 0)
    CONSTRAINT short_text_visible CHECK (VALUE COLLATE "C" !~ U&'^[[:space:]\0085\00A0\1680\2000-\200A\2028\2029\202F\205F\3000]*$');
COMMENT ON DOMAIN project.short_text IS 'Название или наименование: непустая строка до 255 символов';

CREATE DOMAIN project.code_text AS varchar(32)
    CONSTRAINT code_text_trimmed CHECK (VALUE = btrim(VALUE) AND length(VALUE) > 0)
    CONSTRAINT code_text_visible CHECK (VALUE COLLATE "C" !~ U&'^[[:space:]\0085\00A0\1680\2000-\200A\2028\2029\202F\205F\3000]*$');
COMMENT ON DOMAIN project.code_text IS 'Код или номер: непустая строка до 32 символов';

CREATE DOMAIN project.phone_number_new AS varchar(32)
    CONSTRAINT phone_number_check CHECK (VALUE = btrim(VALUE) AND length(VALUE) >= 5
        AND VALUE ~ '^[+0-9() .-]+$' AND VALUE ~ '[0-9]');

CREATE DOMAIN project.email_address_new AS varchar(254)
    CONSTRAINT email_address_check CHECK (VALUE ~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$');

CREATE TEMP TABLE saved_view ON COMMIT DROP AS
SELECT c.oid, c.relname, c.relkind, pg_get_userbyid(c.relowner) AS owner,
       pg_get_viewdef(c.oid) AS def, c.reloptions, c.relacl,
       obj_description(c.oid, 'pg_class') AS descr
FROM pg_class c
WHERE c.relnamespace = 'project'::regnamespace AND c.relkind IN ('v', 'm');

CREATE TEMP TABLE saved_extra ON COMMIT DROP AS
SELECT 1 AS step, r.oid AS ord, pg_get_ruledef(r.oid) AS ddl
FROM pg_rewrite r JOIN saved_view v ON v.oid = r.ev_class
WHERE r.rulename <> '_RETURN'
UNION ALL
SELECT 2, i.indexrelid, pg_get_indexdef(i.indexrelid)
FROM pg_index i JOIN saved_view v ON v.oid = i.indrelid
UNION ALL
SELECT 3, v.oid, format('COMMENT ON COLUMN project.%I.%I IS %L', v.relname, a.attname, col_description(v.oid, a.attnum))
FROM saved_view v JOIN pg_attribute a ON a.attrelid = v.oid AND a.attnum > 0
WHERE col_description(v.oid, a.attnum) IS NOT NULL;

DO $$
DECLARE v record;
BEGIN
    FOR v IN SELECT * FROM saved_view ORDER BY oid DESC LOOP
        EXECUTE format('DROP %s IF EXISTS project.%I CASCADE',
                       CASE v.relkind WHEN 'm' THEN 'MATERIALIZED VIEW' ELSE 'VIEW' END, v.relname);
    END LOOP;
END;
$$;

ALTER TABLE project.employee
    ALTER COLUMN surname    TYPE project.person_name,
    ALTER COLUMN first_name TYPE project.person_name,
    ALTER COLUMN patronymic TYPE project.person_name,
    ALTER COLUMN phone      TYPE project.phone_number_new;
ALTER TABLE project.patient
    ALTER COLUMN surname    TYPE project.person_name,
    ALTER COLUMN first_name TYPE project.person_name,
    ALTER COLUMN patronymic TYPE project.person_name,
    ALTER COLUMN phone      TYPE project.phone_number_new,
    ALTER COLUMN email      TYPE project.email_address_new;
ALTER TABLE project.organization
    ALTER COLUMN name  TYPE project.short_text,
    ALTER COLUMN phone TYPE project.phone_number_new,
    ALTER COLUMN email TYPE project.email_address_new;

ALTER TABLE project.address
    ALTER COLUMN street    TYPE project.short_text,
    ALTER COLUMN house     TYPE project.code_text,
    ALTER COLUMN building  TYPE project.code_text,
    ALTER COLUMN apartment TYPE project.code_text;
ALTER TABLE project.allergen        ALTER COLUMN name TYPE project.short_text;
ALTER TABLE project.building        ALTER COLUMN name TYPE project.short_text;
ALTER TABLE project.city
    ALTER COLUMN name   TYPE project.short_text,
    ALTER COLUMN region TYPE project.short_text;
ALTER TABLE project.country         ALTER COLUMN name TYPE project.short_text;
ALTER TABLE project.department      ALTER COLUMN name TYPE project.short_text;
ALTER TABLE project.diagnosis
    ALTER COLUMN icd_code TYPE project.code_text,
    ALTER COLUMN name     TYPE project.short_text;
ALTER TABLE project.execution_role  ALTER COLUMN name TYPE project.short_text;
ALTER TABLE project.medical_action  ALTER COLUMN name TYPE project.short_text;
ALTER TABLE project.medical_card    ALTER COLUMN card_number TYPE project.code_text;
ALTER TABLE project.permission
    ALTER COLUMN code TYPE project.code_text,
    ALTER COLUMN name TYPE project.short_text;
ALTER TABLE project."position"
    ALTER COLUMN code TYPE project.code_text,
    ALTER COLUMN name TYPE project.short_text;
ALTER TABLE project.qualification   ALTER COLUMN certificate_number TYPE project.code_text;
ALTER TABLE project.role
    ALTER COLUMN code TYPE project.code_text,
    ALTER COLUMN name TYPE project.short_text;
ALTER TABLE project.service
    ALTER COLUMN code TYPE project.code_text,
    ALTER COLUMN name TYPE project.short_text;
ALTER TABLE project.specialty       ALTER COLUMN name TYPE project.short_text;
ALTER TABLE project.ward
    ALTER COLUMN number  TYPE project.code_text,
    ALTER COLUMN purpose TYPE project.short_text;
ALTER TABLE project.account         ALTER COLUMN login TYPE varchar(64);

DROP DOMAIN project.phone_number;
DROP DOMAIN project.email_address;
ALTER DOMAIN project.phone_number_new  RENAME TO phone_number;
ALTER DOMAIN project.email_address_new RENAME TO email_address;
COMMENT ON DOMAIN project.phone_number  IS 'Номер телефона: от 5 до 32 символов, цифры, +, скобки, пробел, точка, дефис';
COMMENT ON DOMAIN project.email_address IS 'Адрес электронной почты до 254 символов';

DO $$
DECLARE v record; e record; a record;
BEGIN
    FOR v IN SELECT * FROM saved_view ORDER BY oid LOOP
        IF v.relkind = 'm' THEN
            EXECUTE format('CREATE MATERIALIZED VIEW project.%I AS %s', v.relname, rtrim(v.def, '; '));
        ELSE
            EXECUTE format('CREATE VIEW project.%I %s AS %s', v.relname,
                CASE WHEN v.reloptions IS NOT NULL
                     THEN 'WITH (' || array_to_string(v.reloptions, ', ') || ')' ELSE '' END,
                rtrim(v.def, '; '));
        END IF;
        EXECUTE format('ALTER %s project.%I OWNER TO %I',
            CASE v.relkind WHEN 'm' THEN 'MATERIALIZED VIEW' ELSE 'VIEW' END, v.relname, v.owner);
        IF v.descr IS NOT NULL THEN
            EXECUTE format('COMMENT ON %s project.%I IS %L',
                CASE v.relkind WHEN 'm' THEN 'MATERIALIZED VIEW' ELSE 'VIEW' END, v.relname, v.descr);
        END IF;
        FOR a IN SELECT x.privilege_type, x.grantee
                 FROM aclexplode(v.relacl) x
                 WHERE x.grantee <> (SELECT oid FROM pg_roles WHERE rolname = v.owner) LOOP
            EXECUTE format('GRANT %s ON project.%I TO %s', a.privilege_type, v.relname,
                CASE a.grantee WHEN 0 THEN 'PUBLIC' ELSE quote_ident(pg_get_userbyid(a.grantee)) END);
        END LOOP;
    END LOOP;
    FOR e IN SELECT * FROM saved_extra ORDER BY step, ord LOOP
        EXECUTE e.ddl;
    END LOOP;
END;
$$;

DO $$
DECLARE n integer;
BEGIN
    SELECT count(*) INTO n FROM pg_class
    WHERE relnamespace = 'project'::regnamespace AND relkind IN ('v', 'm');
    IF n <> (SELECT count(*) FROM saved_view) THEN
        RAISE EXCEPTION 'Восстановлено представлений: %, ожидалось: %', n, (SELECT count(*) FROM saved_view);
    END IF;
    RAISE NOTICE 'Строковые типы обновлены, представлений восстановлено: %', n;
END;
$$;

COMMIT;

ANALYZE project.employee, project.patient, project.organization, project.address, project.allergen,
        project.building, project.city, project.country, project.department, project.diagnosis,
        project.execution_role, project.medical_action, project.medical_card, project.permission,
        project.position, project.qualification, project.role, project.service, project.specialty,
        project.ward, project.account;
