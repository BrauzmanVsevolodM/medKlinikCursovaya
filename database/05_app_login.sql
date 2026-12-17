BEGIN;

CREATE OR REPLACE FUNCTION project.app_account_setting() RETURNS bigint
    LANGUAGE sql STABLE
    SET search_path TO 'pg_catalog'
    AS $$ SELECT nullif(current_setting('project.app_account_id', true), '')::bigint $$;

COMMENT ON FUNCTION project.app_account_setting() IS 'Учётная запись пользователя приложения, переданная сервером через set_config(''project.app_account_id'', id, true).';

CREATE OR REPLACE FUNCTION project.is_schema_owner_session() RETURNS boolean
    LANGUAGE sql STABLE
    SET search_path TO 'pg_catalog'
    AS $$ SELECT session_user = pg_get_userbyid(nspowner) FROM pg_namespace WHERE nspname = 'project' $$;

CREATE OR REPLACE FUNCTION project.is_database_admin() RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'project'
    AS $$
  SELECT (project.is_schema_owner_session()
          OR EXISTS (SELECT FROM pg_roles WHERE rolname = session_user AND rolsuper))
     AND project.app_account_setting() IS NULL
$$;

CREATE OR REPLACE FUNCTION project.current_account_id() RETURNS bigint
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'project'
    AS $$
  SELECT a.account_id FROM project.account a
  WHERE a.status = 'active'
    AND CASE WHEN project.app_account_setting() IS NOT NULL AND project.is_schema_owner_session()
             THEN a.account_id = project.app_account_setting()
             ELSE a.db_login = session_user END
$$;

CREATE OR REPLACE FUNCTION project.app_login_hash(p_login text) RETURNS TABLE(account_id bigint, password_hash text)
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'project'
    AS $$
BEGIN
  IF NOT project.is_database_admin() THEN
    RAISE EXCEPTION 'Only the application service login may read password hashes' USING ERRCODE = '42501';
  END IF;
  RETURN QUERY SELECT a.account_id, a.password_hash::text FROM project.account a
               WHERE a.login = lower(p_login) AND a.status = 'active';
END
$$;

CREATE OR REPLACE FUNCTION project.rls_bypass() RETURNS boolean
    LANGUAGE sql STABLE
    AS $$
  SELECT (pg_catalog.current_setting('search_path') OPERATOR(pg_catalog.=) 'pg_catalog, project'
          AND current_user OPERATOR(pg_catalog.=) (SELECT pg_catalog.pg_get_userbyid(n.nspowner)
                               FROM pg_catalog.pg_namespace n WHERE n.nspname OPERATOR(pg_catalog.=) 'project'))
      OR project.is_database_admin()
$$;

CREATE OR REPLACE FUNCTION project.mobile_my_roles() RETURNS TABLE(code text)
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'project'
    AS $$
  SELECT r.code::text
  FROM project.account_role ar JOIN project.role r USING (role_id)
  WHERE ar.account_id = project.current_account_id()
    AND ar.granted_at <= statement_timestamp()
    AND (ar.revoked_at IS NULL OR ar.revoked_at > statement_timestamp())
  ORDER BY r.code
$$;

CREATE OR REPLACE FUNCTION project.mobile_free_slots(p_work bigint, p_day date, p_minutes integer) RETURNS TABLE(starts_at timestamp with time zone)
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'project'
    AS $$
  SELECT DISTINCT slot FROM project.doctor_schedule s
  JOIN project.work_assignment w ON w.work_id = s.work_id
  CROSS JOIN LATERAL generate_series(s.started_at, s.ended_at, interval '15 minutes') slot
  WHERE s.work_id = p_work AND p_minutes BETWEEN 15 AND 120
    AND (project.has_permission('appointment.book_own') OR project.has_permission('appointment.write'))
    AND slot > statement_timestamp()
    AND (slot AT TIME ZONE 'Europe/Moscow')::date = p_day
    AND slot + make_interval(mins => p_minutes) <= s.ended_at
    AND NOT EXISTS (
      SELECT FROM project.appointment a JOIN project.work_assignment aw ON aw.work_id = a.doctor_work_id
      WHERE a.status NOT IN ('cancelled', 'no_show')
        AND (aw.employee_id = w.employee_id OR project.owns_card(a.card_id))
        AND a.planned_period && tstzrange(slot, slot + make_interval(mins => p_minutes), '[)'))
  ORDER BY slot
$$;

DO $$
DECLARE
    r record;
BEGIN
    FOR r IN SELECT tablename, policyname, qual, with_check FROM pg_catalog.pg_policies WHERE schemaname = 'project' LOOP
        EXECUTE format('ALTER POLICY %I ON project.%I', r.policyname, r.tablename)
            || coalesce(' USING (CASE WHEN project.rls_bypass() THEN true ELSE ' || r.qual || ' END)', '')
            || coalesce(' WITH CHECK (CASE WHEN project.rls_bypass() THEN true ELSE ' || r.with_check || ' END)', '');
    END LOOP;
    FOR r IN SELECT tablename FROM pg_tables WHERE schemaname = 'project' LOOP
        EXECUTE format('CREATE POLICY app_admin_all ON project.%I USING (project.rls_bypass()) WITH CHECK (project.rls_bypass())', r.tablename);
        EXECUTE format('ALTER TABLE project.%I FORCE ROW LEVEL SECURITY', r.tablename);
    END LOOP;
END;
$$;

ALTER FUNCTION project.check_appointment_doctor() SET search_path = pg_catalog, project;

REVOKE ALL ON FUNCTION project.app_login_hash(text) FROM PUBLIC;

COMMIT;
