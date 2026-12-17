BEGIN;
DO $$ BEGIN
  IF to_regnamespace('project') IS NULL THEN
    RAISE EXCEPTION 'Schema project does not exist';
  END IF;
  IF current_setting('server_version_num')::int < 160000 THEN
    RAISE EXCEPTION 'PostgreSQL 16 or newer is required';
  END IF;
END $$;
SET TIME ZONE 'Europe/Moscow';
CREATE EXTENSION IF NOT EXISTS btree_gist WITH SCHEMA project;
SET search_path = project, pg_catalog;
CREATE DOMAIN project.nonblank AS text
  CHECK (VALUE = btrim(VALUE) AND length(VALUE) > 0)
  CONSTRAINT nonblank_has_visible_text
  CHECK (VALUE COLLATE "C" !~ U&'^[[:space:]\0085\00A0\1680\2000-\200A\2028\2029\202F\205F\3000]*$');
CREATE DOMAIN project.phone_number AS text CHECK (
  VALUE = btrim(VALUE) AND length(VALUE) BETWEEN 5 AND 32
  AND VALUE ~ '^[+0-9() .-]+$' AND VALUE ~ '[0-9]');
CREATE DOMAIN project.email_address AS text CHECK (
  length(VALUE) <= 254 AND VALUE ~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$');

CREATE TABLE project.country (
  country_code varchar(2) PRIMARY KEY CHECK (country_code ~ '^[A-Z]{2}$'),
  name project.nonblank NOT NULL UNIQUE
);
CREATE TABLE project.city (
  city_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  country_code varchar(2) NOT NULL REFERENCES project.country ON DELETE RESTRICT,
  region project.nonblank NOT NULL,
  name project.nonblank NOT NULL,
  UNIQUE (country_code, region, name)
);
CREATE TABLE project.address (
  address_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  city_id bigint NOT NULL REFERENCES project.city ON DELETE RESTRICT,
  street project.nonblank,
  house project.nonblank NOT NULL,
  building project.nonblank,
  apartment project.nonblank,
  UNIQUE NULLS NOT DISTINCT (city_id, street, house, building, apartment)
);
CREATE TABLE project.organization (
  organization_id smallint PRIMARY KEY DEFAULT 1 CHECK (organization_id = 1),
  name project.nonblank NOT NULL,
  address_id bigint NOT NULL REFERENCES project.address ON DELETE RESTRICT,
  phone project.phone_number NOT NULL,
  email project.email_address
);
COMMENT ON TABLE project.organization IS 'Одна медицинская организация; филиалы представлены корпусами.';
CREATE TABLE project.building (
  building_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  organization_id smallint NOT NULL DEFAULT 1 REFERENCES project.organization ON DELETE RESTRICT,
  address_id bigint NOT NULL REFERENCES project.address ON DELETE RESTRICT,
  name project.nonblank NOT NULL,
  UNIQUE (organization_id, name)
);
CREATE TABLE project.department (
  department_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  building_id bigint NOT NULL REFERENCES project.building ON DELETE RESTRICT,
  name project.nonblank NOT NULL,
  kind text NOT NULL CHECK (kind IN ('outpatient','inpatient','diagnostic','admission','administrative','support')),
  UNIQUE (building_id, name)
);
CREATE TABLE project.ward (
  ward_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  department_id bigint NOT NULL REFERENCES project.department ON DELETE RESTRICT,
  number project.nonblank NOT NULL,
  floor smallint NOT NULL,
  purpose project.nonblank,
  UNIQUE (department_id, number)
);
CREATE TABLE project.employee (
  employee_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  employee_no varchar(6) NOT NULL UNIQUE CHECK (employee_no ~ '^[A-Za-z0-9]{6}$'),
  surname project.nonblank NOT NULL,
  first_name project.nonblank NOT NULL,
  patronymic project.nonblank,
  phone project.phone_number
);
CREATE TABLE project.position (
  position_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  code project.nonblank NOT NULL UNIQUE,
  name project.nonblank NOT NULL,
  category text NOT NULL CHECK (category IN ('doctor','nurse','technician','administrative','support'))
);
CREATE TABLE project.medical_action (
  action_code text PRIMARY KEY,
  name project.nonblank NOT NULL
);
CREATE TABLE project.position_action (
  position_id bigint NOT NULL REFERENCES project.position ON DELETE RESTRICT,
  action_code text NOT NULL REFERENCES project.medical_action ON DELETE RESTRICT,
  PRIMARY KEY (position_id, action_code)
);
CREATE TABLE project.specialty (
  specialty_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  name project.nonblank NOT NULL UNIQUE
);
CREATE TABLE project.qualification (
  qualification_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  employee_id bigint NOT NULL REFERENCES project.employee ON DELETE RESTRICT,
  specialty_id bigint NOT NULL REFERENCES project.specialty ON DELETE RESTRICT,
  category text NOT NULL CHECK (category IN ('none','second','first','highest')),
  certificate_number project.nonblank NOT NULL UNIQUE,
  valid_from date NOT NULL CHECK (isfinite(valid_from)),
  valid_until date CHECK (isfinite(valid_until) AND valid_until >= valid_from),
  EXCLUDE USING gist (employee_id WITH =, specialty_id WITH =,
    daterange(valid_from, valid_until, '[]') WITH &&)
);
CREATE TABLE project.work_assignment (
  work_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  employee_id bigint NOT NULL REFERENCES project.employee ON DELETE RESTRICT,
  department_id bigint NOT NULL REFERENCES project.department ON DELETE RESTRICT,
  position_id bigint NOT NULL REFERENCES project.position ON DELETE RESTRICT,
  specialty_id bigint REFERENCES project.specialty ON DELETE RESTRICT,
  started_at timestamptz NOT NULL CHECK (isfinite(started_at)),
  ended_at timestamptz CHECK (isfinite(ended_at) AND ended_at > started_at),
  employment_fraction numeric(4,2) NOT NULL DEFAULT 1 CHECK (employment_fraction > 0 AND employment_fraction <= 2),
  EXCLUDE USING gist (employee_id WITH =, department_id WITH =, position_id WITH =,
    tstzrange(started_at, ended_at, '[)') WITH &&)
);
COMMENT ON TABLE project.work_assignment IS 'Сотрудник может одновременно занимать разные должности в разных подразделениях.';
CREATE TABLE project.department_head (
  head_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  department_id bigint NOT NULL REFERENCES project.department ON DELETE RESTRICT,
  work_id bigint NOT NULL REFERENCES project.work_assignment ON DELETE RESTRICT,
  started_at timestamptz NOT NULL CHECK (isfinite(started_at)),
  ended_at timestamptz CHECK (isfinite(ended_at) AND ended_at > started_at),
  EXCLUDE USING gist (department_id WITH =, tstzrange(started_at, ended_at, '[)') WITH &&)
);
CREATE TABLE project.doctor_schedule (
  schedule_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  work_id bigint NOT NULL REFERENCES project.work_assignment ON DELETE RESTRICT,
  started_at timestamptz NOT NULL CHECK (isfinite(started_at)),
  ended_at timestamptz NOT NULL CHECK (isfinite(ended_at) AND ended_at > started_at),
  EXCLUDE USING gist (work_id WITH =, tstzrange(started_at, ended_at, '[)') WITH &&)
);
CREATE TABLE project.patient (
  patient_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  address_id bigint REFERENCES project.address ON DELETE RESTRICT,
  surname project.nonblank NOT NULL,
  first_name project.nonblank NOT NULL,
  patronymic project.nonblank,
  birth_date date NOT NULL CHECK (isfinite(birth_date)),
  sex text CHECK (sex IN ('male','female','unknown')),
  oms_number varchar(16) UNIQUE CHECK (oms_number ~ '^[0-9]{16}$'),
  phone project.phone_number,
  email project.email_address,
  created_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE TABLE project.medical_card (
  card_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  card_number project.nonblank NOT NULL UNIQUE,
  patient_id bigint NOT NULL UNIQUE REFERENCES project.patient ON DELETE RESTRICT,
  opened_on date NOT NULL DEFAULT CURRENT_DATE CHECK (isfinite(opened_on)),
  blood_group text CHECK (blood_group IN ('O','A','B','AB')),
  rh text CHECK (rh IN ('positive','negative'))
);
CREATE TABLE project.allergen (
  allergen_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  name project.nonblank NOT NULL UNIQUE
);
CREATE TABLE project.patient_allergy (
  allergy_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  card_id bigint NOT NULL REFERENCES project.medical_card ON DELETE RESTRICT,
  allergen_id bigint NOT NULL REFERENCES project.allergen ON DELETE RESTRICT,
  reaction project.nonblank NOT NULL,
  identified_on date CHECK (isfinite(identified_on)),
  recorded_at timestamptz NOT NULL DEFAULT clock_timestamp() CHECK (isfinite(recorded_at)),
  author_work_id bigint NOT NULL REFERENCES project.work_assignment ON DELETE RESTRICT,
  UNIQUE (card_id, allergen_id)
);
CREATE FUNCTION project.add_minutes(timestamptz, integer) RETURNS timestamptz
LANGUAGE sql IMMUTABLE STRICT PARALLEL SAFE SET search_path = pg_catalog
AS $$ SELECT ($1 AT TIME ZONE 'UTC' + make_interval(mins => $2)) AT TIME ZONE 'UTC' $$;
CREATE TABLE project.appointment (
  appointment_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  card_id bigint NOT NULL REFERENCES project.medical_card ON DELETE RESTRICT,
  doctor_work_id bigint NOT NULL REFERENCES project.work_assignment ON DELETE RESTRICT,
  planned_at timestamptz NOT NULL CHECK (isfinite(planned_at)),
  duration_minutes integer NOT NULL CHECK (duration_minutes BETWEEN 1 AND 1440),
  planned_period tstzrange GENERATED ALWAYS AS
    (tstzrange(planned_at, project.add_minutes(planned_at, duration_minutes), '[)')) STORED,
  actual_started_at timestamptz CHECK (isfinite(actual_started_at)),
  actual_completed_at timestamptz CHECK (isfinite(actual_completed_at)),
  status text NOT NULL DEFAULT 'scheduled'
    CHECK (status IN ('scheduled','in_progress','completed','cancelled','no_show')),
  complaints project.nonblank,
  examination project.nonblank,
  recommendations project.nonblank,
  result project.nonblank,
  cancellation_reason project.nonblank,
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  CHECK (
    (status IN ('scheduled','cancelled','no_show') AND actual_started_at IS NULL AND actual_completed_at IS NULL
      AND examination IS NULL AND result IS NULL AND recommendations IS NULL)
    OR (status = 'in_progress' AND actual_started_at IS NOT NULL AND actual_completed_at IS NULL)
    OR (status = 'completed' AND actual_started_at IS NOT NULL AND actual_completed_at IS NOT NULL
      AND actual_completed_at > actual_started_at AND result IS NOT NULL)
  ),
  CHECK ((status = 'cancelled') = (cancellation_reason IS NOT NULL)),
  EXCLUDE USING gist (card_id WITH =, planned_period WITH &&)
    WHERE (status NOT IN ('cancelled','no_show')),
  EXCLUDE USING gist (doctor_work_id WITH =, planned_period WITH &&)
    WHERE (status NOT IN ('cancelled','no_show'))
);
CREATE TABLE project.hospitalization (
  hospitalization_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  card_id bigint NOT NULL REFERENCES project.medical_card ON DELETE RESTRICT,
  admitted_at timestamptz NOT NULL CHECK (isfinite(admitted_at)),
  discharged_at timestamptz CHECK (isfinite(discharged_at) AND discharged_at > admitted_at),
  reason project.nonblank NOT NULL,
  outcome text CHECK (outcome IN ('recovered','improved','unchanged','worsened','transferred','deceased','left_against_advice')),
  recommendations project.nonblank,
  CHECK ((discharged_at IS NULL) = (outcome IS NULL)),
  CHECK (discharged_at IS NOT NULL OR recommendations IS NULL),
  EXCLUDE USING gist (card_id WITH =, tstzrange(admitted_at, discharged_at, '[)') WITH &&)
);
CREATE TABLE project.placement (
  placement_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  hospitalization_id bigint NOT NULL REFERENCES project.hospitalization ON DELETE RESTRICT,
  ward_id bigint NOT NULL REFERENCES project.ward ON DELETE RESTRICT,
  started_at timestamptz NOT NULL CHECK (isfinite(started_at)),
  ended_at timestamptz CHECK (isfinite(ended_at) AND ended_at > started_at),
  EXCLUDE USING gist (hospitalization_id WITH =, tstzrange(started_at, ended_at, '[)') WITH &&)
);
CREATE TABLE project.attending_physician (
  care_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  hospitalization_id bigint NOT NULL REFERENCES project.hospitalization ON DELETE RESTRICT,
  doctor_work_id bigint NOT NULL REFERENCES project.work_assignment ON DELETE RESTRICT,
  started_at timestamptz NOT NULL CHECK (isfinite(started_at)),
  ended_at timestamptz CHECK (isfinite(ended_at) AND ended_at > started_at),
  EXCLUDE USING gist (hospitalization_id WITH =, tstzrange(started_at, ended_at, '[)') WITH &&)
);
CREATE TABLE project.diagnosis (
  diagnosis_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  icd_code project.nonblank NOT NULL UNIQUE,
  name project.nonblank NOT NULL
);
CREATE TABLE project.patient_diagnosis (
  record_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  appointment_id bigint REFERENCES project.appointment ON DELETE RESTRICT,
  hospitalization_id bigint REFERENCES project.hospitalization ON DELETE RESTRICT,
  diagnosis_id bigint NOT NULL REFERENCES project.diagnosis ON DELETE RESTRICT,
  author_work_id bigint NOT NULL REFERENCES project.work_assignment ON DELETE RESTRICT,
  recorded_at timestamptz NOT NULL DEFAULT clock_timestamp() CHECK (isfinite(recorded_at)),
  kind text NOT NULL CHECK (kind IN ('primary','concomitant','complication')),
  confirmation text NOT NULL CHECK (confirmation IN ('suspected','confirmed','excluded')),
  note project.nonblank,
  voided_at timestamptz CHECK (isfinite(voided_at) AND voided_at >= recorded_at),
  void_reason project.nonblank,
  CHECK (num_nonnulls(appointment_id, hospitalization_id) = 1),
  CHECK ((voided_at IS NULL) = (void_reason IS NULL))
);
CREATE UNIQUE INDEX diagnosis_primary_appointment ON project.patient_diagnosis (appointment_id)
  WHERE kind = 'primary' AND confirmation = 'confirmed' AND voided_at IS NULL;
CREATE UNIQUE INDEX diagnosis_primary_hospitalization ON project.patient_diagnosis (hospitalization_id)
  WHERE kind = 'primary' AND confirmation = 'confirmed' AND voided_at IS NULL;
CREATE TABLE project.service (
  service_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  code project.nonblank NOT NULL UNIQUE,
  name project.nonblank NOT NULL,
  kind text NOT NULL CHECK (kind IN ('consultation','study','procedure','operation')),
  UNIQUE (name, kind)
);
CREATE TABLE project.medical_order (
  order_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  appointment_id bigint REFERENCES project.appointment ON DELETE RESTRICT,
  hospitalization_id bigint REFERENCES project.hospitalization ON DELETE RESTRICT,
  author_work_id bigint NOT NULL REFERENCES project.work_assignment ON DELETE RESTRICT,
  service_id bigint NOT NULL REFERENCES project.service ON DELETE RESTRICT,
  ordered_at timestamptz NOT NULL DEFAULT clock_timestamp() CHECK (isfinite(ordered_at)),
  instructions project.nonblank,
  cancelled_at timestamptz CHECK (isfinite(cancelled_at) AND cancelled_at >= ordered_at),
  cancellation_reason project.nonblank,
  CHECK (num_nonnulls(appointment_id, hospitalization_id) = 1),
  CHECK ((cancelled_at IS NULL) = (cancellation_reason IS NULL))
);
COMMENT ON TABLE project.medical_order IS 'ORDER переименована: ORDER является ключевым словом SQL. У назначения может быть несколько выполнений.';
CREATE TABLE project.order_execution (
  execution_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  order_id bigint NOT NULL REFERENCES project.medical_order ON DELETE RESTRICT,
  department_id bigint NOT NULL REFERENCES project.department ON DELETE RESTRICT,
  started_at timestamptz NOT NULL DEFAULT clock_timestamp() CHECK (isfinite(started_at)),
  completed_at timestamptz CHECK (isfinite(completed_at) AND completed_at > started_at),
  status text NOT NULL DEFAULT 'in_progress' CHECK (status IN ('in_progress','completed','cancelled')),
  result project.nonblank,
  cancellation_reason project.nonblank,
  CHECK ((status = 'in_progress' AND completed_at IS NULL)
    OR (status IN ('completed','cancelled') AND completed_at IS NOT NULL)),
  CHECK (status <> 'completed' OR result IS NOT NULL),
  CHECK ((status = 'cancelled') = (cancellation_reason IS NOT NULL))
);
CREATE TABLE project.execution_role (
  role_code text PRIMARY KEY,
  name project.nonblank NOT NULL
);
CREATE TABLE project.execution_participant (
  execution_id bigint NOT NULL REFERENCES project.order_execution ON DELETE RESTRICT,
  work_id bigint NOT NULL REFERENCES project.work_assignment ON DELETE RESTRICT,
  role_code text NOT NULL REFERENCES project.execution_role ON DELETE RESTRICT,
  PRIMARY KEY (execution_id, work_id, role_code)
);
CREATE TABLE project.study (
  execution_id bigint PRIMARY KEY REFERENCES project.order_execution ON DELETE RESTRICT,
  specimen project.nonblank,
  method project.nonblank NOT NULL,
  conclusion project.nonblank
);
CREATE TABLE project.procedure_detail (
  execution_id bigint PRIMARY KEY REFERENCES project.order_execution ON DELETE RESTRICT,
  technique project.nonblank NOT NULL,
  body_site project.nonblank
);
CREATE TABLE project.operation_detail (
  execution_id bigint PRIMARY KEY REFERENCES project.order_execution ON DELETE RESTRICT,
  protocol project.nonblank NOT NULL,
  anesthesia project.nonblank,
  complications project.nonblank
);
CREATE TABLE project.account (
  account_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  employee_id bigint UNIQUE REFERENCES project.employee ON DELETE RESTRICT,
  patient_id bigint UNIQUE REFERENCES project.patient ON DELETE RESTRICT,
  login text NOT NULL CHECK (login = btrim(login) AND length(login) BETWEEN 3 AND 64),
  password_hash text NOT NULL CHECK (password_hash ~ '^\$(argon2id|2[aby])\$' AND length(password_hash) >= 50),
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('active','blocked','closed')),
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  db_login name UNIQUE,
  CHECK (num_nonnulls(employee_id, patient_id) = 1)
);
CREATE UNIQUE INDEX account_login_ci ON project.account (lower(login));
COMMENT ON COLUMN project.account.password_hash IS 'Только Argon2id/bcrypt из доверенного серверного приложения. Пароль в открытом виде не хранится.';
COMMENT ON COLUMN project.account.db_login IS 'Необязательная привязка к отдельной LOGIN-роли PostgreSQL для проверяемой идентичности session_user.';
CREATE TABLE project.role (
  role_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  code project.nonblank NOT NULL UNIQUE,
  name project.nonblank NOT NULL,
  account_kind text NOT NULL CHECK (account_kind IN ('employee','patient'))
);
CREATE TABLE project.permission (
  permission_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  code project.nonblank NOT NULL UNIQUE,
  name project.nonblank NOT NULL
);
CREATE TABLE project.role_permission (
  role_id bigint NOT NULL REFERENCES project.role ON DELETE RESTRICT,
  permission_id bigint NOT NULL REFERENCES project.permission ON DELETE RESTRICT,
  PRIMARY KEY (role_id, permission_id)
);
CREATE TABLE project.account_role (
  account_role_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  account_id bigint NOT NULL REFERENCES project.account ON DELETE RESTRICT,
  role_id bigint NOT NULL REFERENCES project.role ON DELETE RESTRICT,
  granted_at timestamptz NOT NULL DEFAULT clock_timestamp() CHECK (isfinite(granted_at)),
  granted_by_employee_id bigint NOT NULL REFERENCES project.employee ON DELETE RESTRICT,
  revoked_at timestamptz CHECK (isfinite(revoked_at) AND revoked_at > granted_at),
  revoked_by_employee_id bigint REFERENCES project.employee ON DELETE RESTRICT,
  CHECK ((revoked_at IS NULL) = (revoked_by_employee_id IS NULL)),
  EXCLUDE USING gist (account_id WITH =, role_id WITH =, tstzrange(granted_at, revoked_at, '[)') WITH &&)
);
CREATE TABLE project.audit_log (
  audit_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  happened_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  actor_account_id bigint REFERENCES project.account ON DELETE RESTRICT,
  database_login name NOT NULL,
  transaction_id text NOT NULL,
  table_name text NOT NULL,
  operation text NOT NULL CHECK (operation IN ('INSERT','UPDATE','DELETE')),
  old_row jsonb,
  new_row jsonb
);
CREATE TABLE project.integrity_lock (
  singleton boolean PRIMARY KEY DEFAULT true CHECK (singleton),
  revision bigint NOT NULL DEFAULT 0,
  validated_revision bigint NOT NULL DEFAULT 0
);
INSERT INTO project.integrity_lock DEFAULT VALUES;
CREATE INDEX ON project.city (country_code);
CREATE INDEX ON project.address (city_id);
CREATE INDEX ON project.building (address_id);
CREATE INDEX ON project.department (building_id);
CREATE INDEX ON project.ward (department_id);
CREATE INDEX ON project.work_assignment (department_id, employee_id);
CREATE INDEX ON project.work_assignment (position_id);
CREATE INDEX ON project.qualification (specialty_id);
CREATE INDEX ON project.department_head (work_id);
CREATE INDEX ON project.patient (address_id);
CREATE INDEX ON project.patient_allergy (allergen_id);
CREATE INDEX ON project.patient_allergy (author_work_id);
CREATE INDEX ON project.appointment (doctor_work_id, planned_at);
CREATE INDEX idx_appointment_card_planned_at ON project.appointment (card_id, planned_at DESC);
CREATE INDEX ON project.placement (ward_id, started_at);
CREATE INDEX ON project.attending_physician (doctor_work_id);
CREATE INDEX ON project.patient_diagnosis (appointment_id, recorded_at);
CREATE INDEX ON project.patient_diagnosis (hospitalization_id, recorded_at);
CREATE INDEX ON project.patient_diagnosis (author_work_id);
CREATE INDEX ON project.patient_diagnosis (diagnosis_id);
CREATE INDEX ON project.medical_order (appointment_id);
CREATE INDEX ON project.medical_order (hospitalization_id);
CREATE INDEX ON project.medical_order (author_work_id);
CREATE INDEX ON project.medical_order (service_id);
CREATE INDEX ON project.order_execution (order_id, started_at);
CREATE INDEX ON project.order_execution (department_id);
CREATE INDEX ON project.execution_participant (work_id);
CREATE INDEX ON project.account_role (role_id);
CREATE INDEX ON project.audit_log (table_name, happened_at);
CREATE INDEX ON project.audit_log (actor_account_id, happened_at);
CREATE FUNCTION project.is_database_admin() RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, project
AS $$ SELECT session_user = pg_get_userbyid(n.nspowner)
       OR EXISTS (SELECT FROM pg_roles WHERE rolname = session_user AND rolsuper)
       FROM pg_namespace n WHERE n.nspname = 'project' $$;
CREATE FUNCTION project.current_account_id() RETURNS bigint
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, project
AS $$ SELECT account_id FROM project.account WHERE db_login = session_user AND status = 'active' $$;
CREATE FUNCTION project.current_employee_id() RETURNS bigint
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, project
AS $$ SELECT employee_id FROM project.account WHERE account_id = project.current_account_id() $$;
CREATE FUNCTION project.has_permission(p_code text) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, project
AS $$ SELECT project.is_database_admin() OR EXISTS (
  SELECT FROM project.account_role ar
  JOIN project.role_permission rp USING (role_id)
  JOIN project.permission p USING (permission_id)
  WHERE ar.account_id = project.current_account_id() AND p.code = p_code
    AND ar.granted_at <= statement_timestamp()
    AND (ar.revoked_at IS NULL OR statement_timestamp() < ar.revoked_at)) $$;
CREATE FUNCTION project.owns_patient(p_patient bigint) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, project
AS $$ SELECT EXISTS (SELECT FROM project.account
  WHERE account_id = project.current_account_id() AND patient_id = p_patient) $$;
CREATE FUNCTION project.owns_card(p_card bigint) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, project
AS $$ SELECT EXISTS (SELECT FROM project.medical_card
  WHERE card_id = p_card AND project.owns_patient(patient_id)) $$;
CREATE FUNCTION project.can_read_card(p_card bigint) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, project
AS $$ SELECT project.has_permission('clinical.read')
  OR (project.has_permission('own.read') AND project.owns_card(p_card)) $$;
CREATE FUNCTION project.context_card(p_appointment bigint, p_hospitalization bigint) RETURNS bigint
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, project
AS $$ SELECT card_id FROM project.appointment WHERE appointment_id = p_appointment
  UNION ALL SELECT card_id FROM project.hospitalization WHERE hospitalization_id = p_hospitalization $$;
CREATE FUNCTION project.order_card(p_order bigint) RETURNS bigint
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, project
AS $$ SELECT project.context_card(appointment_id, hospitalization_id) FROM project.medical_order WHERE order_id = p_order $$;
CREATE FUNCTION project.execution_card(p_execution bigint) RETURNS bigint
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, project
AS $$ SELECT project.order_card(order_id) FROM project.order_execution WHERE execution_id = p_execution $$;
CREATE FUNCTION project.require_permission(p_code text) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, project
AS $$ BEGIN
  IF NOT project.has_permission(p_code) THEN
    RAISE EXCEPTION 'Permission required: %', p_code USING ERRCODE = '42501';
  END IF;
END $$;

CREATE FUNCTION project.work_allowed(p_work bigint, p_department bigint, p_action text,
  p_start timestamptz, p_end timestamptz DEFAULT NULL, p_doctor boolean DEFAULT false)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, project
AS $$ SELECT EXISTS (
  SELECT FROM project.work_assignment w JOIN project.position pos USING (position_id)
  JOIN project.position_action pa ON pa.position_id = w.position_id AND pa.action_code = p_action
  WHERE w.work_id = p_work AND w.department_id = p_department
    AND p_start >= w.started_at AND (w.ended_at IS NULL OR p_start < w.ended_at)
    AND (p_end IS NULL OR w.ended_at IS NULL OR p_end <= w.ended_at)
    AND (NOT p_doctor OR pos.category = 'doctor')
    AND (pos.category <> 'doctor' OR (
      SELECT coalesce(range_agg(daterange(q.valid_from,q.valid_until,'[]')),'{}'::datemultirange)
        @> daterange((p_start AT TIME ZONE 'Europe/Moscow')::date,
          (coalesce(p_end - interval '1 microsecond',p_start) AT TIME ZONE 'Europe/Moscow')::date,'[]')
      FROM project.qualification q WHERE q.employee_id=w.employee_id AND q.specialty_id=w.specialty_id
    ))
) $$;
CREATE FUNCTION project.event_department(p_appointment bigint, p_hospitalization bigint, p_at timestamptz)
RETURNS bigint LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, project
AS $$
  SELECT w.department_id FROM project.appointment a JOIN project.work_assignment w ON w.work_id = a.doctor_work_id
  WHERE a.appointment_id = p_appointment AND a.status IN ('in_progress','completed')
    AND p_at >= a.actual_started_at AND (a.actual_completed_at IS NULL OR p_at <= a.actual_completed_at)
  UNION ALL
  SELECT ward.department_id FROM project.hospitalization h
  JOIN project.placement pl USING (hospitalization_id) JOIN project.ward USING (ward_id)
  WHERE h.hospitalization_id = p_hospitalization AND p_at >= h.admitted_at
    AND (h.discharged_at IS NULL OR p_at <= h.discharged_at)
    AND p_at >= pl.started_at AND (pl.ended_at IS NULL OR p_at < pl.ended_at
      OR (p_at = h.discharged_at AND pl.ended_at = h.discharged_at))
$$;

CREATE FUNCTION project.lock_integrity() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, project
AS $$ BEGIN
  UPDATE project.integrity_lock SET revision = revision + 1 WHERE singleton;
  RETURN NULL;
END $$;
CREATE FUNCTION project.validate_integrity() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, project
AS $$
DECLARE bad bigint;
BEGIN
  IF NOT EXISTS (SELECT FROM project.integrity_lock WHERE revision <> validated_revision) THEN RETURN NULL; END IF;
  UPDATE project.integrity_lock SET validated_revision = revision WHERE singleton;

  SELECT w.ward_id INTO bad FROM project.ward w JOIN project.department d USING (department_id)
    WHERE d.kind <> 'inpatient' LIMIT 1;
  IF FOUND THEN RAISE EXCEPTION 'Ward % must belong to an inpatient department', bad USING ERRCODE='23514'; END IF;
  SELECT w.work_id INTO bad FROM project.work_assignment w JOIN project.position p USING (position_id)
    WHERE (p.category = 'doctor') <> (w.specialty_id IS NOT NULL) LIMIT 1;
  IF FOUND THEN RAISE EXCEPTION 'Work assignment %: specialty is required exactly for doctors', bad USING ERRCODE='23514'; END IF;
  SELECT h.head_id INTO bad FROM project.department_head h JOIN project.work_assignment w USING (work_id)
    WHERE NOT project.work_allowed(h.work_id,h.department_id,'manage_department',h.started_at,h.ended_at)
      OR NOT (tstzrange(w.started_at,w.ended_at,'[)') @> tstzrange(h.started_at,h.ended_at,'[)')) LIMIT 1;
  IF FOUND THEN RAISE EXCEPTION 'Invalid head appointment %', bad USING ERRCODE='23514'; END IF;
  SELECT s.schedule_id INTO bad FROM project.doctor_schedule s
    JOIN project.work_assignment w USING (work_id) JOIN project.department d USING (department_id)
    WHERE d.kind <> 'outpatient' OR NOT project.work_allowed(s.work_id,w.department_id,'consultation',s.started_at,s.ended_at,true) LIMIT 1;
  IF FOUND THEN RAISE EXCEPTION 'Schedule % is outside doctor employment/qualification or outpatient department', bad USING ERRCODE='23514'; END IF;
  SELECT a.schedule_id INTO bad FROM project.doctor_schedule a JOIN project.work_assignment wa ON wa.work_id=a.work_id
    JOIN project.doctor_schedule b ON b.schedule_id>a.schedule_id
    JOIN project.work_assignment wb ON wb.work_id=b.work_id AND wb.employee_id=wa.employee_id
    WHERE tstzrange(a.started_at,a.ended_at,'[)') && tstzrange(b.started_at,b.ended_at,'[)') LIMIT 1;
  IF FOUND THEN RAISE EXCEPTION 'Doctor schedules overlap across workplaces, schedule %', bad USING ERRCODE='23P01'; END IF;

  SELECT patient_id INTO bad FROM project.patient WHERE birth_date > (clock_timestamp() AT TIME ZONE 'Europe/Moscow')::date LIMIT 1;
  IF FOUND THEN RAISE EXCEPTION 'Patient % has a future birth date', bad USING ERRCODE='23514'; END IF;
  SELECT c.card_id INTO bad FROM project.medical_card c JOIN project.patient p USING (patient_id)
    WHERE c.opened_on < p.birth_date OR c.opened_on > (clock_timestamp() AT TIME ZONE 'Europe/Moscow')::date LIMIT 1;
  IF FOUND THEN RAISE EXCEPTION 'Invalid opening date of medical card %', bad USING ERRCODE='23514'; END IF;
  SELECT a.allergy_id INTO bad FROM project.patient_allergy a JOIN project.medical_card c USING (card_id)
    JOIN project.patient p USING (patient_id) JOIN project.work_assignment w ON w.work_id=a.author_work_id
    WHERE a.recorded_at > clock_timestamp() OR (a.recorded_at AT TIME ZONE 'Europe/Moscow')::date < c.opened_on
      OR a.identified_on < p.birth_date OR a.identified_on > (a.recorded_at AT TIME ZONE 'Europe/Moscow')::date
      OR NOT project.work_allowed(a.author_work_id,w.department_id,'diagnose',a.recorded_at,NULL,true) LIMIT 1;
  IF FOUND THEN RAISE EXCEPTION 'Invalid allergy record or author: %', bad USING ERRCODE='23514'; END IF;

  SELECT a.appointment_id INTO bad FROM project.appointment a JOIN project.medical_card c USING (card_id)
    JOIN project.work_assignment w ON w.work_id=a.doctor_work_id
    WHERE (a.planned_at AT TIME ZONE 'Europe/Moscow')::date < c.opened_on
      OR a.actual_started_at > clock_timestamp() OR a.actual_completed_at > clock_timestamp()
      OR (a.actual_started_at AT TIME ZONE 'Europe/Moscow')::date < c.opened_on
      OR (a.status='no_show' AND project.add_minutes(a.planned_at,a.duration_minutes) > clock_timestamp())
      OR (a.status NOT IN ('cancelled','no_show') AND (
        NOT project.work_allowed(a.doctor_work_id,w.department_id,'consultation',a.planned_at,upper(a.planned_period),true)
        OR NOT EXISTS (SELECT FROM project.doctor_schedule s WHERE s.work_id=a.doctor_work_id
          AND tstzrange(s.started_at,s.ended_at,'[)') @> a.planned_period)))
      OR (a.actual_started_at IS NOT NULL AND NOT project.work_allowed(a.doctor_work_id,w.department_id,
        'consultation',a.actual_started_at,a.actual_completed_at,true)) LIMIT 1;
  IF FOUND THEN RAISE EXCEPTION 'Appointment % violates schedule, employment, qualification or dates', bad USING ERRCODE='23514'; END IF;
  SELECT a.appointment_id INTO bad FROM project.appointment a JOIN project.work_assignment wa ON wa.work_id=a.doctor_work_id
    JOIN project.appointment b ON b.appointment_id>a.appointment_id
    JOIN project.work_assignment wb ON wb.work_id=b.doctor_work_id AND wb.employee_id=wa.employee_id
    WHERE a.status NOT IN ('cancelled','no_show') AND b.status NOT IN ('cancelled','no_show')
      AND a.planned_period && b.planned_period LIMIT 1;
  IF FOUND THEN RAISE EXCEPTION 'Doctor has overlapping appointments across workplaces: %', bad USING ERRCODE='23P01'; END IF;
  SELECT a.appointment_id INTO bad FROM project.appointment a JOIN project.work_assignment wa ON wa.work_id=a.doctor_work_id
    JOIN project.appointment b ON b.appointment_id>a.appointment_id JOIN project.work_assignment wb ON wb.work_id=b.doctor_work_id
    WHERE a.actual_started_at IS NOT NULL AND b.actual_started_at IS NOT NULL
      AND (wa.employee_id=wb.employee_id OR a.card_id=b.card_id)
      AND tstzrange(a.actual_started_at,a.actual_completed_at,'[)') && tstzrange(b.actual_started_at,b.actual_completed_at,'[)') LIMIT 1;
  IF FOUND THEN RAISE EXCEPTION 'Actual patient/doctor appointment periods overlap: %', bad USING ERRCODE='23P01'; END IF;

  SELECT h.hospitalization_id INTO bad FROM project.hospitalization h JOIN project.medical_card c USING (card_id)
    WHERE (h.admitted_at AT TIME ZONE 'Europe/Moscow')::date < c.opened_on
      OR h.admitted_at > clock_timestamp() OR h.discharged_at > clock_timestamp() LIMIT 1;
  IF FOUND THEN RAISE EXCEPTION 'Invalid admission/discharge date: %', bad USING ERRCODE='23514'; END IF;
  SELECT placement_id INTO bad FROM project.placement WHERE started_at>clock_timestamp() OR ended_at>clock_timestamp() LIMIT 1;
  IF FOUND THEN RAISE EXCEPTION 'Placement % cannot be dated in the future',bad USING ERRCODE='23514'; END IF;
  SELECT care_id INTO bad FROM project.attending_physician WHERE started_at>clock_timestamp() OR ended_at>clock_timestamp() LIMIT 1;
  IF FOUND THEN RAISE EXCEPTION 'Care period % cannot be dated in the future',bad USING ERRCODE='23514'; END IF;
  SELECT h.hospitalization_id INTO bad FROM project.hospitalization h
    LEFT JOIN project.placement pl USING (hospitalization_id)
    GROUP BY h.hospitalization_id
    HAVING coalesce(range_agg(tstzrange(pl.started_at,pl.ended_at,'[)')) FILTER (WHERE pl.placement_id IS NOT NULL),'{}'::tstzmultirange)
      <> tstzmultirange(tstzrange(h.admitted_at,h.discharged_at,'[)')) LIMIT 1;
  IF FOUND THEN RAISE EXCEPTION 'Placements must continuously cover hospitalization % from admission to discharge', bad USING ERRCODE='23514'; END IF;
  SELECT cp.care_id INTO bad FROM project.attending_physician cp
    JOIN project.hospitalization h USING (hospitalization_id) JOIN project.work_assignment w ON w.work_id=cp.doctor_work_id
    WHERE NOT (tstzrange(h.admitted_at,h.discharged_at,'[)') @> tstzrange(cp.started_at,cp.ended_at,'[)'))
      OR NOT (tstzrange(w.started_at,w.ended_at,'[)') @> tstzrange(cp.started_at,cp.ended_at,'[)'))
      OR NOT project.work_allowed(cp.doctor_work_id,w.department_id,'attend',cp.started_at,cp.ended_at,true)
      OR NOT coalesce((SELECT range_agg(tstzrange(pl.started_at,pl.ended_at,'[)')) @> tstzrange(cp.started_at,cp.ended_at,'[)')
        FROM project.placement pl JOIN project.ward wd USING (ward_id)
        WHERE pl.hospitalization_id=cp.hospitalization_id AND wd.department_id=w.department_id),false) LIMIT 1;
  IF FOUND THEN RAISE EXCEPTION 'Attending physician % does not match employment, hospitalization or placement department', bad USING ERRCODE='23514'; END IF;

  SELECT pd.record_id INTO bad FROM project.patient_diagnosis pd
    WHERE pd.recorded_at > clock_timestamp() OR pd.voided_at > clock_timestamp()
      OR NOT project.work_allowed(pd.author_work_id,project.event_department(pd.appointment_id,pd.hospitalization_id,pd.recorded_at),
        'diagnose',pd.recorded_at,NULL,true) LIMIT 1;
  IF FOUND THEN RAISE EXCEPTION 'Diagnosis record % has invalid context, date or physician authority', bad USING ERRCODE='23514'; END IF;
  SELECT o.order_id INTO bad FROM project.medical_order o
    WHERE o.ordered_at > clock_timestamp() OR o.cancelled_at > clock_timestamp()
      OR NOT project.work_allowed(o.author_work_id,project.event_department(o.appointment_id,o.hospitalization_id,o.ordered_at),
        'order',o.ordered_at,NULL,true) LIMIT 1;
  IF FOUND THEN RAISE EXCEPTION 'Medical order % has invalid context, date or physician authority', bad USING ERRCODE='23514'; END IF;

  SELECT e.execution_id INTO bad FROM project.order_execution e JOIN project.medical_order o USING (order_id)
    WHERE e.started_at < o.ordered_at OR e.started_at > clock_timestamp() OR e.completed_at > clock_timestamp()
      OR (o.cancelled_at IS NOT NULL AND (e.completed_at IS NULL OR e.completed_at > o.cancelled_at OR e.started_at >= o.cancelled_at))
      OR (e.status <> 'cancelled' AND NOT EXISTS (SELECT FROM project.execution_participant p
        WHERE p.execution_id=e.execution_id AND p.role_code='performer')) LIMIT 1;
  IF FOUND THEN RAISE EXCEPTION 'Execution %: invalid dates, cancelled order or missing performer', bad USING ERRCODE='23514'; END IF;
  SELECT p.execution_id INTO bad FROM project.execution_participant p JOIN project.order_execution e USING (execution_id)
    JOIN project.medical_order o USING (order_id) JOIN project.service s USING (service_id)
    WHERE NOT project.work_allowed(p.work_id,e.department_id,
      CASE p.role_code WHEN 'performer' THEN s.kind WHEN 'assistant' THEN 'assist' ELSE 'report_result' END,
      e.started_at,e.completed_at,(p.role_code='reporter' OR (p.role_code='performer' AND s.kind IN ('consultation','operation')))) LIMIT 1;
  IF FOUND THEN RAISE EXCEPTION 'Execution % has a participant without authority in its department/period', bad USING ERRCODE='23514'; END IF;
  SELECT a.execution_id INTO bad FROM project.execution_participant a JOIN project.work_assignment wa ON wa.work_id=a.work_id
    JOIN project.execution_participant b ON b.execution_id=a.execution_id AND b.role_code=a.role_code AND b.work_id>a.work_id
    JOIN project.work_assignment wb ON wb.work_id=b.work_id AND wb.employee_id=wa.employee_id LIMIT 1;
  IF FOUND THEN RAISE EXCEPTION 'Duplicate employee/role through different work assignments in execution %', bad USING ERRCODE='23505'; END IF;
  SELECT e.execution_id INTO bad FROM project.order_execution e JOIN project.medical_order o USING (order_id)
    JOIN project.service s USING (service_id)
    LEFT JOIN project.study st USING (execution_id) LEFT JOIN project.procedure_detail pr USING (execution_id)
    LEFT JOIN project.operation_detail op USING (execution_id)
    WHERE (st.execution_id IS NOT NULL AND s.kind <> 'study')
      OR (pr.execution_id IS NOT NULL AND s.kind <> 'procedure')
      OR (op.execution_id IS NOT NULL AND s.kind <> 'operation')
      OR (e.status='completed' AND ((s.kind='study' AND (st.execution_id IS NULL OR st.conclusion IS NULL))
        OR (s.kind='procedure' AND pr.execution_id IS NULL) OR (s.kind='operation' AND op.execution_id IS NULL))) LIMIT 1;
  IF FOUND THEN RAISE EXCEPTION 'Execution %: missing or mismatched specialized details', bad USING ERRCODE='23514'; END IF;

  SELECT ar.account_role_id INTO bad FROM project.account_role ar JOIN project.account a USING (account_id) JOIN project.role r USING (role_id)
    WHERE (r.account_kind='patient') <> (a.patient_id IS NOT NULL)
      OR ar.granted_at < a.created_at OR ar.granted_at > clock_timestamp() OR ar.revoked_at > clock_timestamp() LIMIT 1;
  IF FOUND THEN RAISE EXCEPTION 'Role assignment % does not match account type or dates', bad USING ERRCODE='23514'; END IF;
  SELECT r.role_id INTO bad FROM project.role r JOIN project.role_permission rp USING (role_id) JOIN project.permission p USING (permission_id)
    WHERE r.account_kind='patient' AND p.code NOT IN ('directory.read','own.read','appointment.book_own','appointment.cancel_own','contacts.edit_own') LIMIT 1;
  IF FOUND THEN RAISE EXCEPTION 'Patient role % cannot contain staff permissions', bad USING ERRCODE='23514'; END IF;
  RETURN NULL;
END $$;
CREATE FUNCTION project.guard_write() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,project
AS $$
DECLARE
  n jsonb := to_jsonb(NEW); o jsonb := to_jsonb(OLD);
  allowed text[]; key_name text; permission_code text; work bigint; ex bigint;
  actor bigint := project.current_employee_id(); admin boolean := project.is_database_admin();
BEGIN
  IF TG_OP='DELETE' THEN
    IF TG_TABLE_NAME IN ('patient','medical_card','patient_allergy','appointment','hospitalization',
      'placement','attending_physician','patient_diagnosis','medical_order','order_execution',
      'execution_participant','study','procedure_detail','operation_detail','account','account_role',
      'work_assignment','qualification','department_head','audit_log') THEN
      RAISE EXCEPTION 'Physical deletion of history is forbidden: %',TG_TABLE_NAME USING ERRCODE='23514';
    END IF;
    IF NOT admin THEN RAISE EXCEPTION 'Only database administrator may delete reference data' USING ERRCODE='42501'; END IF;
    RETURN OLD;
  END IF;
  IF TG_OP='UPDATE' THEN
    FOR key_name IN SELECT a.attname FROM pg_index i
      JOIN pg_attribute a ON a.attrelid=i.indrelid AND a.attnum=ANY(i.indkey)
      WHERE i.indrelid=TG_RELID AND i.indisprimary
    LOOP
      IF n->key_name IS DISTINCT FROM o->key_name THEN
        RAISE EXCEPTION 'Primary keys are immutable' USING ERRCODE='23514';
      END IF;
    END LOOP;
    IF TG_TABLE_NAME IN ('appointment','order_execution') AND o->>'status' IN ('completed','cancelled','no_show') THEN
      RAISE EXCEPTION 'Final document is immutable: %',TG_TABLE_NAME USING ERRCODE='23514';
    END IF;
    CASE TG_TABLE_NAME
      WHEN 'patient_diagnosis' THEN
        allowed:=ARRAY['voided_at','void_reason'];
        IF OLD.voided_at IS NOT NULL THEN RAISE EXCEPTION 'Diagnosis already voided' USING ERRCODE='23514'; END IF;
      WHEN 'medical_order' THEN
        allowed:=ARRAY['cancelled_at','cancellation_reason'];
        IF OLD.cancelled_at IS NOT NULL THEN RAISE EXCEPTION 'Order already cancelled' USING ERRCODE='23514'; END IF;
      WHEN 'work_assignment' THEN allowed:=ARRAY['ended_at','employment_fraction'];
      WHEN 'ward' THEN allowed:=ARRAY['number','floor','purpose'];
      WHEN 'department' THEN allowed:=ARRAY['name','kind'];
      WHEN 'service' THEN allowed:=ARRAY['code','name'];
      WHEN 'position' THEN allowed:=ARRAY['code','name'];
      WHEN 'address' THEN RAISE EXCEPTION 'Shared address is immutable; create a new address and relink' USING ERRCODE='23514';
      WHEN 'hospitalization' THEN
        allowed:=ARRAY['discharged_at','outcome','recommendations'];
        IF OLD.discharged_at IS NOT NULL THEN RAISE EXCEPTION 'Discharge is immutable' USING ERRCODE='23514'; END IF;
      WHEN 'placement' THEN allowed:=ARRAY['ended_at'];
        IF OLD.ended_at IS NOT NULL THEN RAISE EXCEPTION 'Closed placement is immutable' USING ERRCODE='23514'; END IF;
      WHEN 'attending_physician' THEN allowed:=ARRAY['ended_at'];
        IF OLD.ended_at IS NOT NULL THEN RAISE EXCEPTION 'Closed care period is immutable' USING ERRCODE='23514'; END IF;
      WHEN 'medical_card' THEN allowed:=ARRAY['card_number','blood_group','rh'];
      WHEN 'account' THEN allowed:=ARRAY['login','password_hash','status','db_login'];
      WHEN 'account_role' THEN
        allowed:=ARRAY['revoked_at','revoked_by_employee_id'];
        IF OLD.revoked_at IS NOT NULL THEN RAISE EXCEPTION 'Role assignment already revoked' USING ERRCODE='23514'; END IF;
      WHEN 'order_execution' THEN allowed:=ARRAY['completed_at','status','result','cancellation_reason'];
      WHEN 'appointment' THEN
        IF OLD.status='in_progress' THEN
          allowed:=ARRAY['actual_completed_at','status','complaints','examination','recommendations','result'];
          IF NEW.status NOT IN ('in_progress','completed') THEN
            RAISE EXCEPTION 'Invalid appointment transition' USING ERRCODE='23514';
          END IF;
        ELSE
          allowed:=ARRAY['doctor_work_id','planned_at','duration_minutes','planned_period',
            'actual_started_at','actual_completed_at','status','complaints','examination','recommendations','result','cancellation_reason'];
        END IF;
      ELSE NULL;
    END CASE;
    IF allowed IS NOT NULL AND (n-allowed) IS DISTINCT FROM (o-allowed) THEN
      RAISE EXCEPTION 'Historical identifying fields are immutable: %',TG_TABLE_NAME USING ERRCODE='23514';
    END IF;
  END IF;
  IF TG_TABLE_NAME IN ('execution_participant','study','procedure_detail','operation_detail') THEN
    SELECT execution_id INTO ex FROM project.order_execution
      WHERE execution_id=(n->>'execution_id')::bigint AND status<>'in_progress';
    IF FOUND THEN RAISE EXCEPTION 'Add participants/details before finalizing execution %',ex USING ERRCODE='23514'; END IF;
  END IF;
  IF admin THEN RETURN NEW; END IF;

  CASE TG_TABLE_NAME
    WHEN 'address' THEN
      IF TG_OP='INSERT' AND (project.has_permission('patient.write') OR project.has_permission('contacts.edit_own')) THEN RETURN NEW; END IF;
      RAISE EXCEPTION 'Address write denied' USING ERRCODE='42501';
    WHEN 'patient' THEN
      IF TG_OP='UPDATE' AND project.owns_patient(NEW.patient_id) AND project.has_permission('contacts.edit_own') THEN
        IF (n-ARRAY['phone','email','address_id']) IS DISTINCT FROM (o-ARRAY['phone','email','address_id']) THEN
          RAISE EXCEPTION 'Patient may change contacts only' USING ERRCODE='42501';
        END IF;
        RETURN NEW;
      END IF;
      permission_code:='patient.write';
    WHEN 'medical_card' THEN permission_code:='patient.write';
      IF TG_OP='UPDATE' AND NOT project.has_permission('diagnosis.write') AND
        (NEW.blood_group IS DISTINCT FROM OLD.blood_group OR NEW.rh IS DISTINCT FROM OLD.rh) THEN
        RAISE EXCEPTION 'Only medical staff may change blood data' USING ERRCODE='42501';
      END IF;
      IF TG_OP='INSERT' AND NOT project.has_permission('diagnosis.write') AND
        (NEW.blood_group IS NOT NULL OR NEW.rh IS NOT NULL) THEN
        RAISE EXCEPTION 'Only medical staff may enter blood data' USING ERRCODE='42501';
      END IF;
    WHEN 'appointment' THEN
      IF NOT project.has_permission('appointment.write') THEN
        IF NOT project.owns_card(NEW.card_id) THEN RAISE EXCEPTION 'Not your medical card' USING ERRCODE='42501'; END IF;
        IF TG_OP='INSERT' THEN
          PERFORM project.require_permission('appointment.book_own');
          IF NEW.status<>'scheduled' OR NEW.planned_at<=clock_timestamp() OR NEW.actual_started_at IS NOT NULL
            OR NEW.actual_completed_at IS NOT NULL OR NEW.examination IS NOT NULL OR NEW.result IS NOT NULL
            OR NEW.recommendations IS NOT NULL THEN
            RAISE EXCEPTION 'Patient may book a future appointment only' USING ERRCODE='42501';
          END IF;
          NEW.created_at:=clock_timestamp();
        ELSE
          PERFORM project.require_permission('appointment.cancel_own');
          IF OLD.status<>'scheduled' OR OLD.planned_at<=clock_timestamp() OR NEW.status<>'cancelled'
            OR (n-ARRAY['status','cancellation_reason','planned_period']) IS DISTINCT FROM (o-ARRAY['status','cancellation_reason','planned_period']) THEN
            RAISE EXCEPTION 'Patient may only cancel their future scheduled appointment' USING ERRCODE='42501';
          END IF;
        END IF;
        RETURN NEW;
      END IF;
      IF NEW.status IN ('in_progress','completed') THEN
        SELECT employee_id INTO work FROM project.work_assignment WHERE work_id=NEW.doctor_work_id;
        IF work IS DISTINCT FROM actor THEN RAISE EXCEPTION 'Only assigned doctor records the visit' USING ERRCODE='42501'; END IF;
      END IF;
      permission_code:='appointment.write';
    WHEN 'hospitalization' THEN permission_code:='hospital.write';
    WHEN 'placement' THEN permission_code:='hospital.write';
    WHEN 'attending_physician' THEN permission_code:='hospital.write';
    WHEN 'patient_diagnosis' THEN permission_code:='diagnosis.write'; work:=NEW.author_work_id;
    WHEN 'patient_allergy' THEN permission_code:='diagnosis.write'; work:=NEW.author_work_id;
    WHEN 'medical_order' THEN permission_code:='order.write'; work:=NEW.author_work_id;
    WHEN 'order_execution' THEN permission_code:='execution.write';
    WHEN 'execution_participant' THEN permission_code:='execution.write';
    WHEN 'study' THEN permission_code:='execution.write';
    WHEN 'procedure_detail' THEN permission_code:='execution.write';
    WHEN 'operation_detail' THEN permission_code:='execution.write';
    WHEN 'account_role' THEN
      permission_code:='access.manage';
      IF (TG_OP='INSERT' AND NEW.granted_by_employee_id IS DISTINCT FROM actor)
        OR (NEW.revoked_at IS NOT NULL AND NEW.revoked_by_employee_id IS DISTINCT FROM actor) THEN
        RAISE EXCEPTION 'Role grant/revocation author must be the acting employee' USING ERRCODE='42501';
      END IF;
    ELSE RAISE EXCEPTION 'Reference/account changes require database administrator' USING ERRCODE='42501';
  END CASE;
  PERFORM project.require_permission(permission_code);
  IF TG_TABLE_NAME IN ('patient_diagnosis','patient_allergy','medical_order') AND NOT EXISTS (
    SELECT FROM project.work_assignment w WHERE w.work_id=work AND w.employee_id=actor) THEN
    RAISE EXCEPTION 'Medical author must match current employee' USING ERRCODE='42501';
  END IF;
  IF permission_code='execution.write' THEN
    IF TG_TABLE_NAME='order_execution' THEN ex:=NEW.execution_id; ELSE ex:=(n->>'execution_id')::bigint; END IF;
    IF NOT EXISTS (SELECT FROM project.work_assignment w JOIN project.position p USING(position_id)
      WHERE w.employee_id=actor AND p.category IN ('doctor','nurse','technician')
        AND w.department_id=CASE WHEN TG_TABLE_NAME='order_execution' THEN (n->>'department_id')::bigint
          ELSE (SELECT department_id FROM project.order_execution WHERE execution_id=ex) END
        AND tstzrange(w.started_at,w.ended_at,'[)') @> statement_timestamp()) THEN
      RAISE EXCEPTION 'Execution recording requires current medical employment in its department' USING ERRCODE='42501';
    END IF;
  END IF;
  RETURN NEW;
END $$;

CREATE FUNCTION project.close_discharge_periods() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,project
AS $$ BEGIN
  IF OLD.discharged_at IS NULL AND NEW.discharged_at IS NOT NULL THEN
    UPDATE project.placement SET ended_at=NEW.discharged_at
      WHERE hospitalization_id=NEW.hospitalization_id AND ended_at IS NULL;
    UPDATE project.attending_physician SET ended_at=NEW.discharged_at
      WHERE hospitalization_id=NEW.hospitalization_id AND ended_at IS NULL;
  END IF;
  RETURN NULL;
END $$;
CREATE FUNCTION project.audit_change() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,project
AS $$ BEGIN
  INSERT INTO project.audit_log(actor_account_id,database_login,transaction_id,table_name,operation,old_row,new_row)
  VALUES(project.current_account_id(),session_user,pg_current_xact_id()::text,TG_TABLE_NAME,TG_OP,
    to_jsonb(OLD)-'password_hash',to_jsonb(NEW)-'password_hash');
  RETURN NULL;
END $$;
CREATE FUNCTION project.reject_truncate() RETURNS trigger
LANGUAGE plpgsql SET search_path=pg_catalog
AS $$ BEGIN RAISE EXCEPTION 'TRUNCATE is disabled for medical data' USING ERRCODE='42501'; END $$;
CREATE FUNCTION project.reject_audit_mutation() RETURNS trigger
LANGUAGE plpgsql SET search_path=pg_catalog
AS $$ BEGIN RAISE EXCEPTION 'Audit is append-only' USING ERRCODE='42501'; END $$;
CREATE TRIGGER protect_audit BEFORE UPDATE OR DELETE ON project.audit_log
FOR EACH ROW EXECUTE FUNCTION project.reject_audit_mutation();

CREATE FUNCTION project.check_appointment_doctor() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp
AS $$
BEGIN
  IF NOT EXISTS (
    SELECT FROM project.work_assignment w
    JOIN project.position p USING (position_id)
    WHERE w.work_id = NEW.doctor_work_id AND p.category = 'doctor'
  ) THEN
    RAISE EXCEPTION 'Appointment requires a doctor work assignment' USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER c_appointment_doctor BEFORE INSERT OR UPDATE OF doctor_work_id ON project.appointment
FOR EACH ROW EXECUTE FUNCTION project.check_appointment_doctor();

DO $$ DECLARE t record; BEGIN
  FOR t IN SELECT tablename FROM pg_tables WHERE schemaname='project' AND tablename NOT IN ('audit_log','integrity_lock') LOOP
    EXECUTE format('CREATE TRIGGER a_lock BEFORE INSERT OR UPDATE OR DELETE ON project.%I FOR EACH STATEMENT EXECUTE FUNCTION project.lock_integrity()',t.tablename);
    EXECUTE format('CREATE TRIGGER b_guard BEFORE INSERT OR UPDATE OR DELETE ON project.%I FOR EACH ROW EXECUTE FUNCTION project.guard_write()',t.tablename);
    EXECUTE format('CREATE TRIGGER z_audit AFTER INSERT OR UPDATE OR DELETE ON project.%I FOR EACH ROW EXECUTE FUNCTION project.audit_change()',t.tablename);
    EXECUTE format('CREATE CONSTRAINT TRIGGER final_integrity AFTER INSERT OR UPDATE OR DELETE ON project.%I DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION project.validate_integrity()',t.tablename);
  END LOOP;
  FOR t IN SELECT tablename FROM pg_tables WHERE schemaname='project' LOOP
    EXECUTE format('CREATE TRIGGER no_truncate BEFORE TRUNCATE ON project.%I EXECUTE FUNCTION project.reject_truncate()',t.tablename);
  END LOOP;
END $$;
CREATE TRIGGER discharge_periods AFTER UPDATE OF discharged_at ON project.hospitalization
FOR EACH ROW EXECUTE FUNCTION project.close_discharge_periods();
INSERT INTO project.medical_action VALUES
 ('consultation','Приём пациента'),('diagnose','Постановка диагноза'),('order','Оформление назначения'),
 ('attend','Ведение стационарного пациента'),('study','Проведение исследования'),
 ('procedure','Выполнение процедуры'),('operation','Проведение операции'),
 ('assist','Ассистирование'),('report_result','Описание результата'),('manage_department','Руководство подразделением');
INSERT INTO project.position(code,name,category) VALUES
 ('DOCTOR','Врач','doctor'),('SURGEON','Врач-хирург','doctor'),
 ('DIAGNOSTIC_DOCTOR','Врач диагностического подразделения','doctor'),
 ('NURSE','Медицинская сестра / медицинский брат','nurse'),
 ('LAB_TECHNICIAN','Лаборант','technician'),('REGISTRAR','Медицинский регистратор','administrative'),
 ('HEAD_DOCTOR','Заведующий отделением - врач','doctor'),('SUPPORT','Обслуживающий сотрудник','support');
INSERT INTO project.position_action
SELECT p.position_id,a.action_code FROM project.position p CROSS JOIN project.medical_action a
WHERE (p.category='doctor' AND a.action_code IN ('consultation','diagnose','order','attend','assist','report_result'))
   OR (p.code='SURGEON' AND a.action_code IN ('operation','procedure'))
   OR (p.code='DIAGNOSTIC_DOCTOR' AND a.action_code IN ('study','procedure'))
   OR (p.code='NURSE' AND a.action_code IN ('procedure','assist'))
   OR (p.code='LAB_TECHNICIAN' AND a.action_code='study')
   OR (p.code='HEAD_DOCTOR' AND a.action_code='manage_department');
INSERT INTO project.execution_role VALUES ('performer','Исполнитель'),('assistant','Ассистент'),('reporter','Врач, описавший результат');
INSERT INTO project.permission(code,name) VALUES
 ('directory.read','Просмотр общедоступных справочников'),('patient.read','Просмотр регистрационных данных'),
 ('patient.write','Регистрация пациентов и карт'),('clinical.read','Просмотр медицинских данных'),
 ('appointment.write','Работа с приёмами'),('hospital.write','Работа с госпитализациями'),
 ('diagnosis.write','Регистрация диагнозов и аллергий'),('order.write','Оформление назначений'),
 ('execution.write','Регистрация выполнения назначений'),('access.manage','Назначение и отзыв ролей'),
 ('audit.read','Просмотр аудита'),('own.read','Просмотр собственных медицинских данных'),
 ('appointment.book_own','Запись себя на приём'),('appointment.cancel_own','Отмена собственной записи'),
 ('contacts.edit_own','Изменение собственных контактов');
INSERT INTO project.role(code,name,account_kind) VALUES
 ('ADMIN','Администратор доступа','employee'),('REGISTRAR','Регистратор','employee'),
 ('DOCTOR','Врач','employee'),('NURSE','Медицинская сестра / медицинский брат','employee'),
 ('LAB','Сотрудник диагностического подразделения','employee'),('PATIENT','Пациент','patient');
INSERT INTO project.role_permission
SELECT r.role_id,p.permission_id FROM project.role r CROSS JOIN project.permission p WHERE
 (r.code='ADMIN' AND p.code IN ('directory.read','patient.read','access.manage','audit.read')) OR
 (r.code='REGISTRAR' AND p.code IN ('directory.read','patient.read','patient.write','appointment.write','hospital.write')) OR
 (r.code='DOCTOR' AND p.code IN ('directory.read','patient.read','patient.write','clinical.read','appointment.write','hospital.write','diagnosis.write','order.write','execution.write')) OR
 (r.code='NURSE' AND p.code IN ('directory.read','patient.read','clinical.read','hospital.write','execution.write')) OR
 (r.code='LAB' AND p.code IN ('directory.read','clinical.read','execution.write')) OR
 (r.code='PATIENT' AND p.code IN ('directory.read','own.read','appointment.book_own','appointment.cancel_own','contacts.edit_own'));
CREATE FUNCTION project.admit_patient(p_card bigint,p_ward bigint,p_at timestamptz,p_reason text,p_doctor_work bigint DEFAULT NULL)
RETURNS bigint LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,project
AS $$ DECLARE id bigint; BEGIN
  PERFORM project.require_permission('hospital.write');
  INSERT INTO project.hospitalization(card_id,admitted_at,reason) VALUES(p_card,p_at,p_reason) RETURNING hospitalization_id INTO id;
  INSERT INTO project.placement(hospitalization_id,ward_id,started_at) VALUES(id,p_ward,p_at);
  IF p_doctor_work IS NOT NULL THEN
    INSERT INTO project.attending_physician(hospitalization_id,doctor_work_id,started_at) VALUES(id,p_doctor_work,p_at);
  END IF;
  RETURN id;
END $$;
CREATE FUNCTION project.transfer_patient(p_hospitalization bigint,p_ward bigint,p_at timestamptz,p_doctor_work bigint DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,project
AS $$ DECLARE old_placement project.placement; BEGIN
  PERFORM project.require_permission('hospital.write');
  UPDATE project.integrity_lock SET revision=revision+1 WHERE singleton;
  IF p_at>clock_timestamp() THEN RAISE EXCEPTION 'Transfer cannot be in the future' USING ERRCODE='23514'; END IF;
  SELECT pl.* INTO STRICT old_placement FROM project.placement pl JOIN project.hospitalization h USING(hospitalization_id)
    WHERE pl.hospitalization_id=p_hospitalization AND pl.ended_at IS NULL AND h.discharged_at IS NULL FOR UPDATE OF pl;
  IF old_placement.ward_id=p_ward THEN RAISE EXCEPTION 'Patient already in this ward' USING ERRCODE='23514'; END IF;
  UPDATE project.placement SET ended_at=p_at WHERE placement_id=old_placement.placement_id;
  INSERT INTO project.placement(hospitalization_id,ward_id,started_at) VALUES(p_hospitalization,p_ward,p_at);
  IF p_doctor_work IS NOT NULL OR
    (SELECT department_id FROM project.ward WHERE ward_id=old_placement.ward_id)<>
    (SELECT department_id FROM project.ward WHERE ward_id=p_ward) THEN
    UPDATE project.attending_physician SET ended_at=p_at WHERE hospitalization_id=p_hospitalization AND ended_at IS NULL;
    IF p_doctor_work IS NOT NULL THEN
      INSERT INTO project.attending_physician(hospitalization_id,doctor_work_id,started_at) VALUES(p_hospitalization,p_doctor_work,p_at);
    END IF;
  END IF;
END $$;
CREATE FUNCTION project.discharge_patient(p_hospitalization bigint,p_at timestamptz,p_outcome text,p_recommendations text DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,project
AS $$ BEGIN
  PERFORM project.require_permission('hospital.write');
  UPDATE project.hospitalization SET discharged_at=p_at,outcome=p_outcome,recommendations=p_recommendations
    WHERE hospitalization_id=p_hospitalization AND discharged_at IS NULL;
  IF NOT FOUND THEN RAISE EXCEPTION 'No active hospitalization %',p_hospitalization USING ERRCODE='23514'; END IF;
END $$;
SET CONSTRAINTS ALL IMMEDIATE;
CREATE FUNCTION project.can_read_context(p_app bigint,p_hosp bigint) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,project
AS $$ SELECT project.can_read_card(project.context_card(p_app,p_hosp)) $$;
CREATE FUNCTION project.can_read_order(p_id bigint) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,project
AS $$ SELECT project.can_read_card(project.order_card(p_id)) $$;
CREATE FUNCTION project.can_read_execution(p_id bigint) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,project
AS $$ SELECT project.can_read_card(project.execution_card(p_id)) $$;
CREATE FUNCTION project.can_read_hospitalization(p_id bigint) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,project
AS $$ SELECT project.has_permission('hospital.write') OR project.can_read_context(NULL,p_id) $$;
CREATE FUNCTION project.can_read_employee(p_id bigint) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,project
AS $$ SELECT project.has_permission('patient.read') OR (project.has_permission('directory.read') AND EXISTS (
  SELECT FROM project.work_assignment w JOIN project.position p USING(position_id)
  WHERE w.employee_id=p_id AND p.category='doctor')) $$;
CREATE FUNCTION project.can_read_address(p_id bigint) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,project
AS $$ SELECT project.has_permission('patient.read') OR
  (project.has_permission('own.read') AND EXISTS(SELECT FROM project.patient WHERE address_id=p_id AND project.owns_patient(patient_id))) OR
  (project.has_permission('directory.read') AND (EXISTS(SELECT FROM project.building WHERE address_id=p_id)
    OR EXISTS(SELECT FROM project.organization WHERE address_id=p_id))) $$;
CREATE FUNCTION project.change_own_address(p_city bigint,p_street text,p_house text,p_building text DEFAULT NULL,p_apartment text DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,project
AS $$ DECLARE pat bigint; addr bigint; BEGIN
  PERFORM project.require_permission('contacts.edit_own');
  SELECT patient_id INTO pat FROM project.account WHERE account_id=project.current_account_id();
  IF pat IS NULL THEN RAISE EXCEPTION 'Patient account required' USING ERRCODE='42501'; END IF;
  INSERT INTO project.address(city_id,street,house,building,apartment)
    VALUES(p_city,p_street,p_house,p_building,p_apartment) ON CONFLICT DO NOTHING;
  SELECT address_id INTO STRICT addr FROM project.address WHERE city_id=p_city
    AND street IS NOT DISTINCT FROM p_street AND house=p_house
    AND building IS NOT DISTINCT FROM p_building AND apartment IS NOT DISTINCT FROM p_apartment;
  UPDATE project.patient SET address_id=addr WHERE patient_id=pat;
END $$;

DO $$ DECLARE t record; pred text; writer text; BEGIN
  FOR t IN SELECT tablename FROM pg_tables WHERE schemaname='project' LOOP
    EXECUTE format('ALTER TABLE project.%I ENABLE ROW LEVEL SECURITY',t.tablename);
    pred:=NULL; writer:=NULL;
    CASE
      WHEN t.tablename IN ('country','city','organization','building','department','ward','position',
        'medical_action','position_action','specialty','department_head','doctor_schedule','allergen','diagnosis','service','execution_role')
        THEN pred:='project.has_permission(''directory.read'')';
      WHEN t.tablename='address' THEN pred:='project.can_read_address(address_id)'; writer:='project.has_permission(''patient.write'')';
      WHEN t.tablename='employee' THEN pred:='project.can_read_employee(employee_id)';
      WHEN t.tablename='qualification' THEN pred:='project.has_permission(''patient.read'')';
      WHEN t.tablename='work_assignment' THEN pred:='project.has_permission(''patient.read'') OR (project.has_permission(''directory.read'') AND specialty_id IS NOT NULL)';
      WHEN t.tablename='patient' THEN
        pred:='project.has_permission(''patient.read'') OR (project.has_permission(''own.read'') AND project.owns_patient(patient_id))';
        writer:='project.has_permission(''patient.write'') OR (project.has_permission(''contacts.edit_own'') AND project.owns_patient(patient_id))';
      WHEN t.tablename='medical_card' THEN
        pred:='project.has_permission(''patient.read'') OR project.can_read_card(card_id)'; writer:='project.has_permission(''patient.write'')';
      WHEN t.tablename='patient_allergy' THEN pred:='project.can_read_card(card_id)'; writer:='project.has_permission(''diagnosis.write'')';
      WHEN t.tablename='appointment' THEN
        pred:='project.has_permission(''appointment.write'') OR project.can_read_card(card_id)';
        writer:='project.has_permission(''appointment.write'') OR (project.owns_card(card_id) AND (project.has_permission(''appointment.book_own'') OR project.has_permission(''appointment.cancel_own'')))';
      WHEN t.tablename='hospitalization' THEN
        pred:='project.has_permission(''hospital.write'') OR project.can_read_card(card_id)'; writer:='project.has_permission(''hospital.write'')';
      WHEN t.tablename IN ('placement','attending_physician') THEN
        pred:='project.can_read_hospitalization(hospitalization_id)'; writer:='project.has_permission(''hospital.write'')';
      WHEN t.tablename='patient_diagnosis' THEN
        pred:='project.can_read_context(appointment_id,hospitalization_id)'; writer:='project.has_permission(''diagnosis.write'')';
      WHEN t.tablename='medical_order' THEN
        pred:='project.can_read_context(appointment_id,hospitalization_id)'; writer:='project.has_permission(''order.write'')';
      WHEN t.tablename='order_execution' THEN
        pred:='project.can_read_order(order_id)'; writer:='project.has_permission(''execution.write'')';
      WHEN t.tablename IN ('execution_participant','study','procedure_detail','operation_detail') THEN
        pred:='project.can_read_execution(execution_id)'; writer:='project.has_permission(''execution.write'')';
      WHEN t.tablename='account' THEN pred:='account_id=project.current_account_id() OR project.has_permission(''access.manage'')';
      WHEN t.tablename IN ('role','permission','role_permission') THEN pred:='project.has_permission(''access.manage'')';
      WHEN t.tablename='account_role' THEN
        pred:='account_id=project.current_account_id() OR project.has_permission(''access.manage'')'; writer:='project.has_permission(''access.manage'')';
      WHEN t.tablename='audit_log' THEN pred:='project.has_permission(''audit.read'')';
      ELSE NULL;
    END CASE;
    IF pred IS NOT NULL THEN
      EXECUTE format('CREATE POLICY read_rows ON project.%I FOR SELECT USING (%s)',t.tablename,pred);
    END IF;
    IF writer IS NOT NULL THEN
      EXECUTE format('CREATE POLICY insert_rows ON project.%I FOR INSERT WITH CHECK (%s)',t.tablename,writer);
      EXECUTE format('CREATE POLICY update_rows ON project.%I FOR UPDATE USING (%s) WITH CHECK (%s)',t.tablename,writer,writer);
    END IF;
  END LOOP;
END $$;
CREATE VIEW project.order_summary WITH (security_invoker=true) AS
SELECT o.order_id,o.appointment_id,o.hospitalization_id,o.service_id,o.ordered_at,
  CASE WHEN o.cancelled_at IS NOT NULL THEN 'cancelled'
    WHEN count(e.execution_id) FILTER(WHERE e.status='in_progress')>0 THEN 'in_progress'
    WHEN count(e.execution_id) FILTER(WHERE e.status='completed')>0 THEN 'has_results'
    ELSE 'pending' END AS status,
  count(e.execution_id) FILTER(WHERE e.status='completed') AS completed_executions
FROM project.medical_order o LEFT JOIN project.order_execution e USING(order_id) GROUP BY o.order_id;
CREATE VIEW project.current_inpatients WITH (security_invoker=true) AS
SELECT h.hospitalization_id,h.card_id,h.admitted_at,p.ward_id,w.department_id
FROM project.hospitalization h JOIN project.placement p USING(hospitalization_id)
JOIN project.ward w USING(ward_id) WHERE h.discharged_at IS NULL AND p.ended_at IS NULL;
CREATE FUNCTION project.bind_database_login(p_account bigint,p_login name) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,project
AS $$ DECLARE r record; f record; patient_account boolean; BEGIN
  IF NOT project.is_database_admin() THEN RAISE EXCEPTION 'Database administrator only' USING ERRCODE='42501'; END IF;
  SELECT * INTO r FROM pg_roles WHERE rolname=p_login;
  IF NOT FOUND THEN RAISE EXCEPTION 'Create a restricted LOGIN role first'; END IF;
  IF NOT r.rolcanlogin OR r.rolsuper OR r.rolbypassrls OR r.rolcreatedb OR r.rolcreaterole OR r.rolreplication
    OR EXISTS(SELECT FROM pg_auth_members WHERE member=r.oid)
    OR EXISTS(SELECT FROM pg_namespace WHERE nspowner=r.oid)
    OR EXISTS(SELECT FROM pg_class WHERE relowner=r.oid)
    OR EXISTS(SELECT FROM pg_database WHERE datdba=r.oid)
    OR EXISTS(SELECT FROM pg_proc WHERE proowner=r.oid) THEN
    RAISE EXCEPTION 'Use a dedicated unprivileged LOGIN role without memberships or owned objects' USING ERRCODE='42501';
  END IF;
  UPDATE project.account SET db_login=p_login WHERE account_id=p_account AND (db_login IS NULL OR db_login=p_login);
  IF NOT FOUND THEN RAISE EXCEPTION 'Account absent or already bound to another role'; END IF;
  SELECT patient_id IS NOT NULL INTO patient_account FROM project.account WHERE account_id=p_account;
  EXECUTE format('GRANT CONNECT ON DATABASE %I TO %I',current_database(),p_login);
  EXECUTE format('GRANT USAGE ON SCHEMA project TO %I',p_login);
  FOR r IN SELECT tablename FROM pg_tables WHERE schemaname='project' AND tablename NOT IN ('account','integrity_lock','employee') LOOP
    EXECUTE format('GRANT SELECT ON project.%I TO %I',r.tablename,p_login);
  END LOOP;
  EXECUTE format('GRANT SELECT(account_id,employee_id,patient_id,login,status,created_at) ON project.account TO %I',p_login);
  IF patient_account THEN
    EXECUTE format('GRANT SELECT(employee_id,surname,first_name,patronymic) ON project.employee TO %I',p_login);
    EXECUTE format('GRANT UPDATE(phone,email) ON project.patient TO %I',p_login);
  ELSE
    EXECUTE format('GRANT SELECT ON project.employee TO %I',p_login);
    EXECUTE format('GRANT INSERT,UPDATE ON project.patient TO %I',p_login);
    EXECUTE format('GRANT INSERT ON project.address TO %I',p_login);
  END IF;
  EXECUTE format('GRANT SELECT ON project.order_summary,project.current_inpatients TO %I',p_login);
  EXECUTE format('GRANT INSERT,UPDATE ON project.medical_card,project.patient_allergy,project.appointment,project.hospitalization,project.placement,project.attending_physician,project.patient_diagnosis,project.medical_order,project.order_execution,project.execution_participant,project.study,project.procedure_detail,project.operation_detail,project.account_role TO %I',p_login);
  EXECUTE format('GRANT USAGE ON ALL SEQUENCES IN SCHEMA project TO %I',p_login);
  FOR f IN SELECT p.oid::regprocedure AS signature FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname='project' AND p.proname IN ('add_minutes','current_account_id','current_employee_id',
      'has_permission','owns_patient','owns_card','can_read_card','can_read_context','can_read_order',
      'can_read_execution','can_read_hospitalization','can_read_employee','can_read_address',
      'admit_patient','transfer_patient','discharge_patient','change_own_address') LOOP
    EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO %I',f.signature,p_login);
  END LOOP;
END $$;
REVOKE ALL ON ALL TABLES IN SCHEMA project FROM PUBLIC;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA project FROM PUBLIC;
DO $$ DECLARE f record; BEGIN
  FOR f IN
    SELECT p.oid::regprocedure AS signature
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname='project'
      AND NOT EXISTS (
        SELECT FROM pg_depend d
        WHERE d.classid='pg_proc'::regclass AND d.objid=p.oid AND d.deptype='e'
      )
      AND EXISTS (
        SELECT FROM aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a
        WHERE a.grantee=0 AND a.privilege_type='EXECUTE'
      )
  LOOP
    EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM PUBLIC',f.signature);
  END LOOP;
END $$;
REVOKE ALL ON SCHEMA project FROM PUBLIC;
SET CONSTRAINTS ALL IMMEDIATE;
COMMIT;
