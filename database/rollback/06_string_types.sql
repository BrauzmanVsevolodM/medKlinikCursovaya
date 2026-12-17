BEGIN;
SET LOCAL search_path = pg_catalog;

CREATE DOMAIN project.phone_number_old AS text
    CONSTRAINT phone_number_check CHECK (VALUE = btrim(VALUE) AND length(VALUE) >= 5 AND length(VALUE) <= 32
        AND VALUE ~ '^[+0-9() .-]+$' AND VALUE ~ '[0-9]');
CREATE DOMAIN project.email_address_old AS text
    CONSTRAINT email_address_check CHECK (length(VALUE) <= 254 AND VALUE ~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$');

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
    ALTER COLUMN surname    TYPE project.nonblank,
    ALTER COLUMN first_name TYPE project.nonblank,
    ALTER COLUMN patronymic TYPE project.nonblank,
    ALTER COLUMN phone      TYPE project.phone_number_old;
ALTER TABLE project.patient
    ALTER COLUMN surname    TYPE project.nonblank,
    ALTER COLUMN first_name TYPE project.nonblank,
    ALTER COLUMN patronymic TYPE project.nonblank,
    ALTER COLUMN phone      TYPE project.phone_number_old,
    ALTER COLUMN email      TYPE project.email_address_old;
ALTER TABLE project.organization
    ALTER COLUMN name  TYPE project.nonblank,
    ALTER COLUMN phone TYPE project.phone_number_old,
    ALTER COLUMN email TYPE project.email_address_old;

ALTER TABLE project.address
    ALTER COLUMN street    TYPE project.nonblank,
    ALTER COLUMN house     TYPE project.nonblank,
    ALTER COLUMN building  TYPE project.nonblank,
    ALTER COLUMN apartment TYPE project.nonblank;
ALTER TABLE project.allergen        ALTER COLUMN name TYPE project.nonblank;
ALTER TABLE project.building        ALTER COLUMN name TYPE project.nonblank;
ALTER TABLE project.city
    ALTER COLUMN name   TYPE project.nonblank,
    ALTER COLUMN region TYPE project.nonblank;
ALTER TABLE project.country         ALTER COLUMN name TYPE project.nonblank;
ALTER TABLE project.department      ALTER COLUMN name TYPE project.nonblank;
ALTER TABLE project.diagnosis
    ALTER COLUMN icd_code TYPE project.nonblank,
    ALTER COLUMN name     TYPE project.nonblank;
ALTER TABLE project.execution_role  ALTER COLUMN name TYPE project.nonblank;
ALTER TABLE project.medical_action  ALTER COLUMN name TYPE project.nonblank;
ALTER TABLE project.medical_card    ALTER COLUMN card_number TYPE project.nonblank;
ALTER TABLE project.permission
    ALTER COLUMN code TYPE project.nonblank,
    ALTER COLUMN name TYPE project.nonblank;
ALTER TABLE project."position"
    ALTER COLUMN code TYPE project.nonblank,
    ALTER COLUMN name TYPE project.nonblank;
ALTER TABLE project.qualification   ALTER COLUMN certificate_number TYPE project.nonblank;
ALTER TABLE project.role
    ALTER COLUMN code TYPE project.nonblank,
    ALTER COLUMN name TYPE project.nonblank;
ALTER TABLE project.service
    ALTER COLUMN code TYPE project.nonblank,
    ALTER COLUMN name TYPE project.nonblank;
ALTER TABLE project.specialty       ALTER COLUMN name TYPE project.nonblank;
ALTER TABLE project.ward
    ALTER COLUMN number  TYPE project.nonblank,
    ALTER COLUMN purpose TYPE project.nonblank;
ALTER TABLE project.account         ALTER COLUMN login TYPE text;

DROP DOMAIN project.person_name;
DROP DOMAIN project.short_text;
DROP DOMAIN project.code_text;
DROP DOMAIN project.phone_number;
DROP DOMAIN project.email_address;
ALTER DOMAIN project.phone_number_old  RENAME TO phone_number;
ALTER DOMAIN project.email_address_old RENAME TO email_address;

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
    RAISE NOTICE 'Типы возвращены, представлений восстановлено: %', n;
END;
$$;

COMMIT;

ANALYZE project.employee, project.patient, project.organization, project.address, project.allergen,
        project.building, project.city, project.country, project.department, project.diagnosis,
        project.execution_role, project.medical_action, project.medical_card, project.permission,
        project.position, project.qualification, project.role, project.service, project.specialty,
        project.ward, project.account;
