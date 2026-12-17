BEGIN;
SET LOCAL search_path = pg_catalog;

CREATE DOMAIN project.reason_text AS varchar(500)
    CONSTRAINT reason_text_trimmed CHECK (VALUE = btrim(VALUE) AND length(VALUE) > 0)
    CONSTRAINT reason_text_visible CHECK (VALUE COLLATE "C" !~ U&'^[[:space:]\0085\00A0\1680\2000-\200A\2028\2029\202F\205F\3000]*$');
COMMENT ON DOMAIN project.reason_text IS 'Причина или основание: непустая строка до 500 символов';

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

ALTER TABLE project.execution_participant
    ALTER COLUMN role_code TYPE project.code_text;
ALTER TABLE project.execution_role
    ALTER COLUMN role_code TYPE project.code_text;
ALTER TABLE project.position_action
    ALTER COLUMN action_code TYPE project.code_text;
ALTER TABLE project.medical_action
    ALTER COLUMN action_code TYPE project.code_text;
ALTER TABLE project.study
    ALTER COLUMN specimen TYPE project.short_text,
    ALTER COLUMN method TYPE project.short_text;
ALTER TABLE project.procedure_detail
    ALTER COLUMN technique TYPE project.short_text,
    ALTER COLUMN body_site TYPE project.short_text;
ALTER TABLE project.operation_detail
    ALTER COLUMN anesthesia TYPE project.short_text;
ALTER TABLE project.patient_allergy
    ALTER COLUMN reaction TYPE project.short_text;
ALTER TABLE project.medical_order
    ALTER COLUMN cancellation_reason TYPE project.short_text;
ALTER TABLE project.order_execution
    ALTER COLUMN cancellation_reason TYPE project.reason_text;
ALTER TABLE project.appointment
    ALTER COLUMN cancellation_reason TYPE project.reason_text;
ALTER TABLE project.patient_diagnosis
    ALTER COLUMN void_reason TYPE project.reason_text;
ALTER TABLE project.hospitalization
    ALTER COLUMN reason TYPE project.reason_text;
ALTER TABLE project.account
    ALTER COLUMN password_hash TYPE varchar(255);
ALTER TABLE project.audit_log
    ALTER COLUMN transaction_id TYPE varchar(20),
    ALTER COLUMN table_name TYPE varchar(63);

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

ANALYZE project.execution_participant, project.execution_role, project.position_action, project.medical_action, project.study, project.procedure_detail, project.operation_detail, project.patient_allergy, project.medical_order, project.order_execution, project.appointment, project.patient_diagnosis, project.hospitalization, project.account, project.audit_log;
