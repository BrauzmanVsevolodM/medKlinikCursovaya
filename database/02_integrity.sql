BEGIN;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT FROM pg_catalog.pg_constraint
        WHERE contypid = 'project.nonblank'::regtype
          AND conname = 'nonblank_has_visible_text'
    ) THEN
        ALTER DOMAIN project.nonblank ADD CONSTRAINT nonblank_has_visible_text
        CHECK (VALUE COLLATE "C" !~ U&'^[[:space:]\0085\00A0\1680\2000-\200A\2028\2029\202F\205F\3000]*$');
    END IF;
END;
$$;

CREATE OR REPLACE FUNCTION project.check_appointment_doctor() RETURNS trigger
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

REVOKE EXECUTE ON FUNCTION project.check_appointment_doctor() FROM PUBLIC;

CREATE OR REPLACE TRIGGER c_appointment_doctor BEFORE INSERT OR UPDATE OF doctor_work_id ON project.appointment
FOR EACH ROW EXECUTE FUNCTION project.check_appointment_doctor();

DO $$
DECLARE
    bad_id bigint;
BEGIN
    SELECT a.appointment_id INTO bad_id
    FROM project.appointment a
    JOIN project.work_assignment w ON w.work_id = a.doctor_work_id
    JOIN project.position p USING (position_id)
    WHERE p.category <> 'doctor'
    LIMIT 1;

    IF FOUND THEN
        RAISE EXCEPTION 'Appointment % has a non-doctor work assignment', bad_id
            USING ERRCODE = '23514';
    END IF;
END;
$$;

CREATE INDEX IF NOT EXISTS idx_appointment_card_planned_at
ON project.appointment (card_id, planned_at DESC);

CREATE OR REPLACE FUNCTION project.guard_write() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog', 'project'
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
          allowed:=ARRAY['planned_period','actual_completed_at','status','complaints','examination','recommendations','result'];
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

CREATE INDEX IF NOT EXISTS idx_patient_surname ON project.patient (surname);

CREATE OR REPLACE PROCEDURE project.register_patient(
    IN p_surname text,
    IN p_first_name text,
    IN p_birth_date date,
    OUT p_patient_id bigint
)
LANGUAGE plpgsql
SECURITY INVOKER
AS $$
BEGIN
    INSERT INTO project.patient (surname, first_name, birth_date)
    VALUES (p_surname, p_first_name, p_birth_date)
    RETURNING patient_id INTO p_patient_id;
END;
$$;

REVOKE EXECUTE ON PROCEDURE project.register_patient(text, text, date) FROM PUBLIC;

ALTER TABLE project.patient
    ADD CONSTRAINT patient_created_at_finite CHECK (isfinite(created_at));

COMMIT;
