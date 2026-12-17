BEGIN;
SET LOCAL TIME ZONE 'Europe/Moscow';

CREATE OR REPLACE FUNCTION project.patient_age(p_birth date)
RETURNS integer
LANGUAGE sql STABLE
AS $$
    SELECT extract(year FROM age(current_date, p_birth))::integer
$$;

CREATE OR REPLACE FUNCTION project.department_report(p_from date, p_to date)
RETURNS TABLE (department_id bigint, department text, kind text, staff integer,
               appointments integer, completed integer, hospitalizations integer,
               executions integer, operations integer)
LANGUAGE sql STABLE SECURITY INVOKER
AS $$
    SELECT d.department_id, d.name, d.kind,
           (SELECT count(DISTINCT w.employee_id) FROM project.work_assignment w
             WHERE w.department_id = d.department_id
               AND w.started_at < p_to + 1 AND (w.ended_at IS NULL OR w.ended_at > p_from))::integer,
           (SELECT count(*) FROM project.appointment a JOIN project.work_assignment w ON w.work_id = a.doctor_work_id
             WHERE w.department_id = d.department_id AND a.planned_at >= p_from AND a.planned_at < p_to + 1)::integer,
           (SELECT count(*) FROM project.appointment a JOIN project.work_assignment w ON w.work_id = a.doctor_work_id
             WHERE w.department_id = d.department_id AND a.status = 'completed'
               AND a.planned_at >= p_from AND a.planned_at < p_to + 1)::integer,
           (SELECT count(DISTINCT pl.hospitalization_id) FROM project.placement pl JOIN project.ward wd USING (ward_id)
             WHERE wd.department_id = d.department_id
               AND pl.started_at < p_to + 1 AND (pl.ended_at IS NULL OR pl.ended_at > p_from))::integer,
           (SELECT count(*) FROM project.order_execution e
             WHERE e.department_id = d.department_id AND e.started_at >= p_from AND e.started_at < p_to + 1)::integer,
           (SELECT count(*) FROM project.order_execution e JOIN project.operation_detail USING (execution_id)
             WHERE e.department_id = d.department_id AND e.started_at >= p_from AND e.started_at < p_to + 1)::integer
    FROM project.department d
    ORDER BY d.department_id
$$;

CREATE OR REPLACE FUNCTION project.format_fio(p_surname text, p_first_name text, p_patronymic text DEFAULT NULL)
RETURNS text
LANGUAGE sql IMMUTABLE
AS $$
    SELECT p_surname || ' ' || left(p_first_name, 1) || '.' || coalesce(' ' || left(p_patronymic, 1) || '.', '')
$$;

CREATE OR REPLACE FUNCTION project.mask_oms(p_oms text)
RETURNS text
LANGUAGE sql IMMUTABLE
AS $$
    SELECT CASE WHEN p_oms IS NULL THEN NULL ELSE repeat('*', length(p_oms) - 4) || right(p_oms, 4) END
$$;

CREATE OR REPLACE FUNCTION project.patient_timeline(p_patient bigint)
RETURNS TABLE (event_at timestamptz, event_type text, description text, department text)
LANGUAGE sql STABLE SECURITY INVOKER
AS $$
    SELECT a.planned_at, 'Приём',
           project.format_fio(e.surname, e.first_name, e.patronymic) || ': ' ||
           CASE a.status WHEN 'completed' THEN coalesce(a.result, 'приём завершён')
                         WHEN 'cancelled' THEN 'отменён (' || a.cancellation_reason || ')'
                         WHEN 'no_show' THEN 'неявка' ELSE 'запланирован' END,
           d.name
    FROM project.medical_card c
    JOIN project.appointment a USING (card_id)
    JOIN project.work_assignment w ON w.work_id = a.doctor_work_id
    JOIN project.employee e USING (employee_id)
    JOIN project.department d USING (department_id)
    WHERE c.patient_id = p_patient
    UNION ALL
    SELECT h.admitted_at, 'Госпитализация', h.reason ||
           coalesce(', выписан ' || to_char(h.discharged_at, 'DD.MM.YYYY'), ', находится в стационаре'),
           (SELECT d.name FROM project.placement pl JOIN project.ward wd USING (ward_id) JOIN project.department d USING (department_id)
             WHERE pl.hospitalization_id = h.hospitalization_id ORDER BY pl.started_at LIMIT 1)
    FROM project.medical_card c JOIN project.hospitalization h USING (card_id)
    WHERE c.patient_id = p_patient
    UNION ALL
    SELECT pd.recorded_at, 'Диагноз', dg.icd_code || ' ' || dg.name || ' (' || pd.confirmation || ')', NULL
    FROM project.medical_card c
    JOIN project.appointment a USING (card_id)
    JOIN project.patient_diagnosis pd ON pd.appointment_id = a.appointment_id
    JOIN project.diagnosis dg USING (diagnosis_id)
    WHERE c.patient_id = p_patient AND pd.voided_at IS NULL
    UNION ALL
    SELECT ex.started_at, 'Назначение', sv.name || ': ' || coalesce(ex.result, ex.status), d.name
    FROM project.medical_card c
    JOIN project.appointment a USING (card_id)
    JOIN project.medical_order o ON o.appointment_id = a.appointment_id
    JOIN project.service sv USING (service_id)
    JOIN project.order_execution ex USING (order_id)
    JOIN project.department d ON d.department_id = ex.department_id
    WHERE c.patient_id = p_patient
    ORDER BY 1
$$;

CREATE OR REPLACE FUNCTION project.doctor_load(p_work bigint, p_month date)
RETURNS numeric
LANGUAGE sql STABLE SECURITY INVOKER
AS $$
    SELECT round(100 * coalesce((SELECT sum(a.duration_minutes) FROM project.appointment a
                     WHERE a.doctor_work_id = p_work AND a.status NOT IN ('cancelled','no_show')
                       AND date_trunc('month', a.planned_at) = date_trunc('month', p_month::timestamptz)), 0)
                 / nullif((SELECT sum(extract(epoch FROM s.ended_at - s.started_at)) / 60 FROM project.doctor_schedule s
                     WHERE s.work_id = p_work
                       AND date_trunc('month', s.started_at) = date_trunc('month', p_month::timestamptz)), 0), 1)
$$;

CREATE OR REPLACE FUNCTION project.stay_days(p_hospitalization bigint)
RETURNS integer
LANGUAGE sql STABLE SECURITY INVOKER
AS $$
    SELECT (coalesce(discharged_at, clock_timestamp())::date - admitted_at::date)::integer
    FROM project.hospitalization WHERE hospitalization_id = p_hospitalization
$$;

CREATE OR REPLACE VIEW project.v_doctor_workload WITH (security_invoker = true) AS
WITH sch AS (
    SELECT work_id, date_trunc('month', started_at)::date AS month,
           sum(extract(epoch FROM ended_at - started_at)) / 3600 AS schedule_hours
    FROM project.doctor_schedule GROUP BY 1, 2
), app AS (
    SELECT doctor_work_id AS work_id, date_trunc('month', planned_at)::date AS month,
           count(*) FILTER (WHERE status NOT IN ('cancelled','no_show')) AS booked,
           count(*) FILTER (WHERE status = 'completed') AS completed,
           count(*) FILTER (WHERE status = 'no_show') AS no_show,
           coalesce(sum(duration_minutes) FILTER (WHERE status NOT IN ('cancelled','no_show')), 0) AS booked_minutes
    FROM project.appointment GROUP BY 1, 2
)
SELECT w.work_id, project.format_fio(e.surname, e.first_name, e.patronymic) AS doctor,
       sp.name AS specialty, d.name AS department, sch.month,
       round(sch.schedule_hours, 1) AS schedule_hours,
       coalesce(app.booked, 0) AS booked, coalesce(app.completed, 0) AS completed,
       coalesce(app.no_show, 0) AS no_show, coalesce(app.booked_minutes, 0) AS booked_minutes,
       round(100 * coalesce(app.booked_minutes, 0) / (sch.schedule_hours * 60), 1) AS load_percent
FROM sch
JOIN project.work_assignment w USING (work_id)
JOIN project.employee e USING (employee_id)
JOIN project.department d USING (department_id)
LEFT JOIN project.specialty sp USING (specialty_id)
LEFT JOIN app ON app.work_id = sch.work_id AND app.month = sch.month;

CREATE OR REPLACE VIEW project.v_department_report WITH (security_invoker = true) AS
SELECT d.department_id, d.name AS department, d.kind, b.name AS building,
       (SELECT project.format_fio(e.surname, e.first_name, e.patronymic)
          FROM project.department_head h JOIN project.work_assignment w USING (work_id) JOIN project.employee e USING (employee_id)
         WHERE h.department_id = d.department_id AND (h.ended_at IS NULL OR h.ended_at > clock_timestamp())) AS head,
       (SELECT count(DISTINCT w.employee_id) FROM project.work_assignment w
         WHERE w.department_id = d.department_id AND (w.ended_at IS NULL OR w.ended_at > clock_timestamp())) AS staff,
       (SELECT count(*) FROM project.ward wd WHERE wd.department_id = d.department_id) AS wards,
       (SELECT count(*) FROM project.current_inpatients ci WHERE ci.department_id = d.department_id) AS current_inpatients,
       (SELECT count(*) FROM project.appointment a JOIN project.work_assignment w ON w.work_id = a.doctor_work_id
         WHERE w.department_id = d.department_id AND a.status = 'completed') AS completed_appointments,
       (SELECT count(*) FROM project.order_execution ex WHERE ex.department_id = d.department_id AND ex.status = 'completed') AS completed_executions
FROM project.department d
JOIN project.building b USING (building_id);

CREATE OR REPLACE VIEW project.v_patient_card WITH (security_invoker = true) AS
SELECT p.patient_id, c.card_id, c.card_number,
       p.surname || ' ' || p.first_name || coalesce(' ' || p.patronymic, '') AS full_name,
       project.patient_age(p.birth_date) AS age,
       CASE p.sex WHEN 'male' THEN 'М' WHEN 'female' THEN 'Ж' ELSE '-' END AS sex,
       project.mask_oms(p.oms_number) AS oms_masked,
       c.blood_group || CASE c.rh WHEN 'positive' THEN ' Rh+' WHEN 'negative' THEN ' Rh-' ELSE '' END AS blood,
       (SELECT string_agg(al.name, ', ' ORDER BY al.name) FROM project.patient_allergy pa JOIN project.allergen al USING (allergen_id)
         WHERE pa.card_id = c.card_id) AS allergies,
       (SELECT max(a.actual_completed_at) FROM project.appointment a WHERE a.card_id = c.card_id AND a.status = 'completed') AS last_visit,
       (SELECT min(a.planned_at) FROM project.appointment a WHERE a.card_id = c.card_id AND a.status = 'scheduled'
          AND a.planned_at > clock_timestamp()) AS next_visit,
       (SELECT wd.number || ' (' || d.name || ')' FROM project.current_inpatients ci
          JOIN project.ward wd USING (ward_id) JOIN project.department d ON d.department_id = ci.department_id
         WHERE ci.card_id = c.card_id) AS current_ward
FROM project.patient p
JOIN project.medical_card c USING (patient_id);

CREATE OR REPLACE VIEW project.v_appointment_schedule WITH (security_invoker = true) AS
SELECT a.appointment_id, a.planned_at, upper(a.planned_period) AS planned_end, a.duration_minutes, a.status,
       project.format_fio(p.surname, p.first_name, p.patronymic) AS patient, c.card_number,
       project.format_fio(e.surname, e.first_name, e.patronymic) AS doctor,
       pos.name AS position, sp.name AS specialty, d.name AS department, b.name AS building,
       ad.street || ', д. ' || ad.house || coalesce(', корп. ' || ad.building, '') AS building_address
FROM project.appointment a
JOIN project.medical_card c USING (card_id)
JOIN project.patient p USING (patient_id)
JOIN project.work_assignment w ON w.work_id = a.doctor_work_id
JOIN project.employee e ON e.employee_id = w.employee_id
JOIN project.position pos ON pos.position_id = w.position_id
LEFT JOIN project.specialty sp ON sp.specialty_id = w.specialty_id
JOIN project.department d ON d.department_id = w.department_id
JOIN project.building b ON b.building_id = d.building_id
JOIN project.address ad ON ad.address_id = b.address_id;

CREATE OR REPLACE VIEW project.v_current_staff WITH (security_invoker = true) AS
SELECT e.employee_id, e.employee_no, project.format_fio(e.surname, e.first_name, e.patronymic) AS employee,
       pos.name AS position, pos.category, d.name AS department, sp.name AS specialty,
       w.employment_fraction, w.started_at::date AS since,
       q.category AS qualification_category, q.valid_until AS certificate_until,
       EXISTS (SELECT FROM project.department_head h WHERE h.work_id = w.work_id
               AND (h.ended_at IS NULL OR h.ended_at > clock_timestamp())) AS is_head
FROM project.work_assignment w
JOIN project.employee e USING (employee_id)
JOIN project.position pos USING (position_id)
JOIN project.department d USING (department_id)
LEFT JOIN project.specialty sp USING (specialty_id)
LEFT JOIN LATERAL (SELECT q.category, q.valid_until FROM project.qualification q
                    WHERE q.employee_id = w.employee_id AND q.specialty_id = w.specialty_id
                    ORDER BY q.valid_from DESC LIMIT 1) q ON true
WHERE w.started_at <= clock_timestamp() AND (w.ended_at IS NULL OR w.ended_at > clock_timestamp());

CREATE OR REPLACE VIEW project.v_inpatient_card WITH (security_invoker = true) AS
SELECT h.hospitalization_id, c.card_number,
       project.format_fio(p.surname, p.first_name, p.patronymic) AS patient,
       project.patient_age(p.birth_date) AS age, h.admitted_at, h.reason,
       project.stay_days(h.hospitalization_id) AS days,
       wd.number AS ward, d.name AS department,
       (SELECT project.format_fio(e.surname, e.first_name, e.patronymic)
          FROM project.attending_physician ap JOIN project.work_assignment w ON w.work_id = ap.doctor_work_id
          JOIN project.employee e USING (employee_id)
         WHERE ap.hospitalization_id = h.hospitalization_id AND ap.ended_at IS NULL) AS attending_doctor,
       (SELECT string_agg(dg.icd_code || ' ' || dg.name, '; ' ORDER BY pd.recorded_at)
          FROM project.patient_diagnosis pd JOIN project.diagnosis dg USING (diagnosis_id)
         WHERE pd.hospitalization_id = h.hospitalization_id AND pd.voided_at IS NULL) AS diagnoses
FROM project.current_inpatients ci
JOIN project.hospitalization h USING (hospitalization_id)
JOIN project.medical_card c ON c.card_id = h.card_id
JOIN project.patient p USING (patient_id)
JOIN project.ward wd ON wd.ward_id = ci.ward_id
JOIN project.department d ON d.department_id = ci.department_id;

CREATE OR REPLACE VIEW project.v_orders_journal WITH (security_invoker = true) AS
SELECT o.order_id, o.ordered_at,
       CASE WHEN o.appointment_id IS NOT NULL THEN 'Амбулаторно' ELSE 'Стационар' END AS context,
       project.format_fio(p.surname, p.first_name, p.patronymic) AS patient,
       project.format_fio(ea.surname, ea.first_name, ea.patronymic) AS author,
       sv.name AS service, sv.kind AS service_kind, os.status AS order_status,
       ex.started_at AS executed_at, dex.name AS executed_in,
       (SELECT project.format_fio(e.surname, e.first_name, e.patronymic) FROM project.execution_participant ep
          JOIN project.work_assignment w ON w.work_id = ep.work_id JOIN project.employee e USING (employee_id)
         WHERE ep.execution_id = ex.execution_id AND ep.role_code = 'performer' LIMIT 1) AS performer,
       coalesce(st.conclusion, ex.result) AS result
FROM project.medical_order o
JOIN project.order_summary os USING (order_id)
JOIN project.service sv ON sv.service_id = o.service_id
JOIN project.work_assignment wa ON wa.work_id = o.author_work_id
JOIN project.employee ea ON ea.employee_id = wa.employee_id
JOIN project.medical_card c ON c.card_id = project.order_card(o.order_id)
JOIN project.patient p ON p.patient_id = c.patient_id
LEFT JOIN project.order_execution ex ON ex.order_id = o.order_id
LEFT JOIN project.department dex ON dex.department_id = ex.department_id
LEFT JOIN project.study st ON st.execution_id = ex.execution_id;

CREATE OR REPLACE VIEW project.v_access_matrix WITH (security_invoker = true) AS
SELECT a.account_id, a.login, a.status AS account_status,
       coalesce(project.format_fio(e.surname, e.first_name, e.patronymic),
                project.format_fio(p.surname, p.first_name, p.patronymic)) AS owner,
       CASE WHEN a.employee_id IS NOT NULL THEN 'Сотрудник' ELSE 'Пациент' END AS owner_kind,
       r.code AS role, pm.code AS permission, pm.name AS permission_name,
       ar.granted_at, ar.revoked_at,
       (a.status = 'active' AND (ar.revoked_at IS NULL OR ar.revoked_at > clock_timestamp())) AS is_active
FROM project.account a
LEFT JOIN project.employee e ON e.employee_id = a.employee_id
LEFT JOIN project.patient p ON p.patient_id = a.patient_id
JOIN project.account_role ar ON ar.account_id = a.account_id
JOIN project.role r ON r.role_id = ar.role_id
JOIN project.role_permission rp ON rp.role_id = r.role_id
JOIN project.permission pm ON pm.permission_id = rp.permission_id;

CREATE OR REPLACE VIEW project.v_qualification_expiry WITH (security_invoker = true) AS
SELECT q.qualification_id, project.format_fio(e.surname, e.first_name, e.patronymic) AS employee,
       sp.name AS specialty, q.category, q.certificate_number, q.valid_from, q.valid_until,
       q.valid_until - current_date AS days_left,
       CASE WHEN q.valid_until IS NULL THEN 'бессрочно'
            WHEN q.valid_until < current_date THEN 'истёк'
            WHEN q.valid_until < current_date + 60 THEN 'истекает в течение 60 дней'
            ELSE 'действует' END AS state
FROM project.qualification q
JOIN project.employee e USING (employee_id)
JOIN project.specialty sp USING (specialty_id);

CREATE OR REPLACE VIEW project.v_scheduled_appointments WITH (security_invoker = true) AS
SELECT appointment_id, card_id, doctor_work_id, planned_at, duration_minutes, status, complaints, cancellation_reason
FROM project.appointment
WHERE status = 'scheduled'
WITH LOCAL CHECK OPTION;

CREATE OR REPLACE RULE v_scheduled_appointments_delete AS
ON DELETE TO project.v_scheduled_appointments
DO INSTEAD
    UPDATE project.appointment
       SET status = 'cancelled', cancellation_reason = 'Отменено через представление расписания'
     WHERE appointment_id = OLD.appointment_id AND status = 'scheduled';

CREATE MATERIALIZED VIEW IF NOT EXISTS project.mv_monthly_stats AS
WITH months AS (
    SELECT generate_series(date '2026-09-01', date_trunc('month', current_date)::date, interval '1 month')::date AS month
)
SELECT d.department_id, d.name AS department, m.month,
       (SELECT count(*) FROM project.appointment a JOIN project.work_assignment w ON w.work_id = a.doctor_work_id
         WHERE w.department_id = d.department_id AND date_trunc('month', a.planned_at)::date = m.month) AS appointments,
       (SELECT count(*) FROM project.appointment a JOIN project.work_assignment w ON w.work_id = a.doctor_work_id
         WHERE w.department_id = d.department_id AND a.status = 'completed'
           AND date_trunc('month', a.planned_at)::date = m.month) AS completed_appointments,
       (SELECT count(DISTINCT pl.hospitalization_id) FROM project.placement pl JOIN project.ward wd USING (ward_id)
         WHERE wd.department_id = d.department_id AND date_trunc('month', pl.started_at)::date = m.month) AS admissions,
       (SELECT count(*) FROM project.order_execution ex
         WHERE ex.department_id = d.department_id AND date_trunc('month', ex.started_at)::date = m.month) AS executions
FROM project.department d CROSS JOIN months m
WITH DATA;
CREATE UNIQUE INDEX IF NOT EXISTS mv_monthly_stats_department_month_idx ON project.mv_monthly_stats (department_id, month);

CREATE OR REPLACE PROCEDURE project.register_patient_with_card(
    IN p_surname text, IN p_first_name text, IN p_patronymic text, IN p_birth_date date, IN p_sex text,
    IN p_oms text, IN p_phone text, IN p_email text,
    IN p_city_id bigint, IN p_street text, IN p_house text, IN p_building text, IN p_apartment text,
    OUT p_patient_id bigint, OUT p_card_id bigint)
LANGUAGE plpgsql SECURITY INVOKER
AS $$
DECLARE
    v_address bigint;
BEGIN
    IF p_street IS NOT NULL THEN
        SELECT address_id INTO v_address FROM project.address
         WHERE city_id = p_city_id AND street = p_street AND house = p_house
           AND building IS NOT DISTINCT FROM p_building AND apartment IS NOT DISTINCT FROM p_apartment;
        IF NOT FOUND THEN
            INSERT INTO project.address (city_id, street, house, building, apartment)
            VALUES (p_city_id, p_street, p_house, p_building, p_apartment) RETURNING address_id INTO v_address;
        END IF;
    END IF;
    INSERT INTO project.patient (surname, first_name, patronymic, birth_date, sex, oms_number, phone, email, address_id)
    VALUES (p_surname, p_first_name, p_patronymic, p_birth_date, coalesce(p_sex, 'unknown'), p_oms, p_phone, p_email, v_address)
    RETURNING patient_id INTO p_patient_id;
    INSERT INTO project.medical_card (patient_id) VALUES (p_patient_id) RETURNING card_id INTO p_card_id;
END;
$$;

CREATE OR REPLACE PROCEDURE project.reschedule_appointment(
    IN p_appointment bigint, IN p_new_at timestamptz, IN p_minutes integer DEFAULT NULL)
LANGUAGE plpgsql SECURITY INVOKER
AS $$
DECLARE
    v_app project.appointment;
BEGIN
    SELECT * INTO v_app FROM project.appointment WHERE appointment_id = p_appointment FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Приём % не найден', p_appointment USING ERRCODE = 'P0002';
    END IF;
    IF v_app.status <> 'scheduled' THEN
        RAISE EXCEPTION 'Перенести можно только запланированный приём (сейчас: %)', v_app.status USING ERRCODE = '23514';
    END IF;
    IF p_new_at <= clock_timestamp() THEN
        RAISE EXCEPTION 'Новое время приёма должно быть в будущем' USING ERRCODE = '23514';
    END IF;
    IF NOT EXISTS (SELECT FROM project.doctor_schedule s WHERE s.work_id = v_app.doctor_work_id
                   AND s.started_at <= p_new_at
                   AND s.ended_at >= p_new_at + make_interval(mins => coalesce(p_minutes, v_app.duration_minutes))) THEN
        RAISE EXCEPTION 'Время % не попадает в смену врача', to_char(p_new_at, 'DD.MM.YYYY HH24:MI') USING ERRCODE = '23514';
    END IF;
    UPDATE project.appointment
       SET planned_at = p_new_at, duration_minutes = coalesce(p_minutes, duration_minutes)
     WHERE appointment_id = p_appointment;
EXCEPTION
    WHEN exclusion_violation THEN
        RAISE EXCEPTION 'На это время у врача или пациента уже есть приём' USING ERRCODE = '23P01';
END;
$$;

CREATE OR REPLACE PROCEDURE project.delete_schedule_shift(IN p_schedule bigint)
LANGUAGE plpgsql SECURITY INVOKER
AS $$
DECLARE
    v_shift project.doctor_schedule;
    v_busy integer;
BEGIN
    SELECT * INTO v_shift FROM project.doctor_schedule WHERE schedule_id = p_schedule FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Смена % не найдена', p_schedule USING ERRCODE = 'P0002';
    END IF;
    SELECT count(*) INTO v_busy FROM project.appointment a
     WHERE a.doctor_work_id = v_shift.work_id AND a.status NOT IN ('cancelled','no_show')
       AND a.planned_period && tstzrange(v_shift.started_at, v_shift.ended_at, '[)');
    IF v_busy > 0 THEN
        RAISE EXCEPTION 'На смену записано пациентов: %. Сначала перенесите или отмените приёмы', v_busy USING ERRCODE = '23503';
    END IF;
    DELETE FROM project.doctor_schedule WHERE schedule_id = p_schedule;
END;
$$;

CREATE OR REPLACE PROCEDURE project.get_patient_history(IN p_patient bigint, INOUT p_result refcursor DEFAULT 'patient_history')
LANGUAGE plpgsql SECURITY INVOKER
AS $$
BEGIN
    OPEN p_result FOR SELECT * FROM project.patient_timeline(p_patient);
END;
$$;

CREATE OR REPLACE PROCEDURE project.hire_employee(
    IN p_employee_no text, IN p_surname text, IN p_first_name text, IN p_patronymic text, IN p_phone text,
    IN p_department_id bigint, IN p_position_code text, IN p_specialty text, IN p_fraction numeric,
    IN p_certificate text, IN p_category text, IN p_started date,
    OUT p_employee_id bigint, OUT p_work_id bigint)
LANGUAGE plpgsql SECURITY INVOKER
AS $$
DECLARE
    v_position bigint;
    v_specialty bigint;
BEGIN
    SELECT position_id INTO v_position FROM project.position WHERE code = p_position_code;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Должность % не найдена', p_position_code USING ERRCODE = 'P0002';
    END IF;
    IF p_specialty IS NOT NULL THEN
        INSERT INTO project.specialty (name) VALUES (p_specialty) ON CONFLICT (name) DO NOTHING;
        SELECT specialty_id INTO v_specialty FROM project.specialty WHERE name = p_specialty;
    END IF;
    INSERT INTO project.employee (employee_no, surname, first_name, patronymic, phone)
    VALUES (p_employee_no, p_surname, p_first_name, p_patronymic, p_phone) RETURNING employee_id INTO p_employee_id;
    IF p_certificate IS NOT NULL THEN
        INSERT INTO project.qualification (employee_id, specialty_id, category, certificate_number, valid_from)
        VALUES (p_employee_id, v_specialty, coalesce(p_category, 'none'), p_certificate, p_started);
    END IF;
    INSERT INTO project.work_assignment (employee_id, department_id, position_id, specialty_id, started_at, employment_fraction)
    VALUES (p_employee_id, p_department_id, v_position, v_specialty, p_started, coalesce(p_fraction, 1))
    RETURNING work_id INTO p_work_id;
END;
$$;

CREATE OR REPLACE PROCEDURE project.generate_schedule(
    IN p_work bigint, IN p_from date, IN p_to date, IN p_start time, IN p_end time,
    IN p_weekdays integer[] DEFAULT ARRAY[1,2,3,4,5], INOUT p_created integer DEFAULT NULL)
LANGUAGE plpgsql SECURITY INVOKER
AS $$
BEGIN
    IF p_end <= p_start THEN
        RAISE EXCEPTION 'Окончание смены должно быть позже начала' USING ERRCODE = '23514';
    END IF;
    INSERT INTO project.doctor_schedule (work_id, started_at, ended_at)
    SELECT p_work, g.day::date + p_start, g.day::date + p_end
    FROM generate_series(p_from, p_to, interval '1 day') AS g(day)
    WHERE extract(isodow FROM g.day) = ANY (p_weekdays)
      AND NOT EXISTS (SELECT FROM project.doctor_schedule s WHERE s.work_id = p_work
                      AND tstzrange(s.started_at, s.ended_at, '[)') && tstzrange(g.day::date + p_start, g.day::date + p_end, '[)'));
    GET DIAGNOSTICS p_created = ROW_COUNT;
END;
$$;

CREATE OR REPLACE PROCEDURE project.cancel_appointment(IN p_appointment bigint, IN p_reason text)
LANGUAGE plpgsql SECURITY INVOKER
AS $$
BEGIN
    IF coalesce(btrim(p_reason), '') = '' THEN
        RAISE EXCEPTION 'Укажите причину отмены' USING ERRCODE = '23514';
    END IF;
    UPDATE project.appointment SET status = 'cancelled', cancellation_reason = p_reason
     WHERE appointment_id = p_appointment AND status = 'scheduled';
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Приём % не найден или уже не в статусе «запланирован»', p_appointment USING ERRCODE = '23514';
    END IF;
END;
$$;

CREATE OR REPLACE PROCEDURE project.complete_appointment(
    IN p_appointment bigint, IN p_complaints text, IN p_examination text, IN p_result text,
    IN p_recommendations text DEFAULT NULL, IN p_icd text DEFAULT NULL, IN p_confirmation text DEFAULT 'suspected')
LANGUAGE plpgsql SECURITY INVOKER
AS $$
DECLARE
    v_app project.appointment;
    v_diagnosis bigint;
BEGIN
    SELECT * INTO v_app FROM project.appointment WHERE appointment_id = p_appointment FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Приём % не найден', p_appointment USING ERRCODE = 'P0002';
    END IF;
    IF v_app.status = 'scheduled' THEN
        UPDATE project.appointment SET status = 'in_progress', actual_started_at = clock_timestamp(), complaints = p_complaints
         WHERE appointment_id = p_appointment;
    ELSIF v_app.status <> 'in_progress' THEN
        RAISE EXCEPTION 'Приём % уже закрыт (статус %)', p_appointment, v_app.status USING ERRCODE = '23514';
    END IF;
    IF p_icd IS NOT NULL THEN
        SELECT diagnosis_id INTO v_diagnosis FROM project.diagnosis WHERE icd_code = p_icd;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'Код МКБ-10 % отсутствует в справочнике', p_icd USING ERRCODE = 'P0002';
        END IF;
        INSERT INTO project.patient_diagnosis (appointment_id, diagnosis_id, author_work_id, kind, confirmation)
        VALUES (p_appointment, v_diagnosis, v_app.doctor_work_id, 'primary', p_confirmation);
    END IF;
    UPDATE project.appointment
       SET status = 'completed', actual_completed_at = clock_timestamp(),
           examination = p_examination, result = p_result, recommendations = p_recommendations
     WHERE appointment_id = p_appointment;
END;
$$;

CREATE OR REPLACE PROCEDURE project.create_order(
    IN p_author_work bigint, IN p_service_code text, IN p_appointment bigint DEFAULT NULL,
    IN p_hospitalization bigint DEFAULT NULL, IN p_instructions text DEFAULT NULL, INOUT p_order_id bigint DEFAULT NULL)
LANGUAGE plpgsql SECURITY INVOKER
AS $$
DECLARE
    v_service bigint;
    v_department bigint;
BEGIN
    SELECT service_id INTO v_service FROM project.service WHERE code = p_service_code;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Услуга % не найдена', p_service_code USING ERRCODE = 'P0002';
    END IF;
    v_department := project.event_department(p_appointment, p_hospitalization, clock_timestamp());
    IF v_department IS NULL THEN
        RAISE EXCEPTION 'Назначение можно оформить только во время приёма или госпитализации' USING ERRCODE = '23514';
    END IF;
    IF NOT project.work_allowed(p_author_work, v_department, 'order', clock_timestamp(), NULL, true) THEN
        RAISE EXCEPTION 'Сотрудник не имеет права назначать в этом отделении' USING ERRCODE = '42501';
    END IF;
    INSERT INTO project.medical_order (appointment_id, hospitalization_id, author_work_id, service_id, instructions)
    VALUES (p_appointment, p_hospitalization, p_author_work, v_service, p_instructions)
    RETURNING order_id INTO p_order_id;
END;
$$;

CREATE OR REPLACE PROCEDURE project.record_execution(
    IN p_order bigint, IN p_department bigint, IN p_performer_work bigint,
    IN p_result text, IN p_conclusion text DEFAULT NULL, IN p_reporter_work bigint DEFAULT NULL,
    IN p_assistant_work bigint DEFAULT NULL, IN p_detail text DEFAULT NULL,
    INOUT p_execution_id bigint DEFAULT NULL)
LANGUAGE plpgsql SECURITY INVOKER
AS $$
DECLARE
    v_kind text;
BEGIN
    SELECT sv.kind INTO v_kind FROM project.medical_order o JOIN project.service sv USING (service_id)
     WHERE o.order_id = p_order AND o.cancelled_at IS NULL;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Назначение % не найдено или отменено', p_order USING ERRCODE = 'P0002';
    END IF;
    INSERT INTO project.order_execution (order_id, department_id) VALUES (p_order, p_department)
    RETURNING execution_id INTO p_execution_id;
    INSERT INTO project.execution_participant VALUES (p_execution_id, p_performer_work, 'performer');
    IF p_reporter_work IS NOT NULL THEN
        INSERT INTO project.execution_participant VALUES (p_execution_id, p_reporter_work, 'reporter');
    END IF;
    IF p_assistant_work IS NOT NULL THEN
        INSERT INTO project.execution_participant VALUES (p_execution_id, p_assistant_work, 'assistant');
    END IF;
    CASE v_kind
        WHEN 'study' THEN
            INSERT INTO project.study (execution_id, method, conclusion) VALUES (p_execution_id, p_detail, coalesce(p_conclusion, p_result));
        WHEN 'procedure' THEN
            INSERT INTO project.procedure_detail (execution_id, technique) VALUES (p_execution_id, p_detail);
        WHEN 'operation' THEN
            INSERT INTO project.operation_detail (execution_id, protocol) VALUES (p_execution_id, coalesce(p_detail, p_result));
        ELSE NULL;
    END CASE;
    UPDATE project.order_execution SET status = 'completed', completed_at = clock_timestamp(), result = p_result
     WHERE execution_id = p_execution_id;
END;
$$;

CREATE OR REPLACE PROCEDURE project.grant_role(IN p_account bigint, IN p_role_code text, IN p_by_employee bigint)
LANGUAGE plpgsql SECURITY INVOKER
AS $$
DECLARE
    v_role bigint;
BEGIN
    SELECT role_id INTO v_role FROM project.role WHERE code = p_role_code;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Роль % не найдена', p_role_code USING ERRCODE = 'P0002';
    END IF;
    IF EXISTS (SELECT FROM project.account_role WHERE account_id = p_account AND role_id = v_role AND revoked_at IS NULL) THEN
        RAISE EXCEPTION 'Роль % уже выдана', p_role_code USING ERRCODE = '23505';
    END IF;
    INSERT INTO project.account_role (account_id, role_id, granted_by_employee_id) VALUES (p_account, v_role, p_by_employee);
END;
$$;

CREATE OR REPLACE PROCEDURE project.revoke_role(IN p_account bigint, IN p_role_code text, IN p_by_employee bigint)
LANGUAGE plpgsql SECURITY INVOKER
AS $$
BEGIN
    UPDATE project.account_role ar SET revoked_at = clock_timestamp(), revoked_by_employee_id = p_by_employee
      FROM project.role r
     WHERE r.role_id = ar.role_id AND r.code = p_role_code AND ar.account_id = p_account AND ar.revoked_at IS NULL;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'У учётной записи % нет действующей роли %', p_account, p_role_code USING ERRCODE = 'P0002';
    END IF;
END;
$$;

CREATE OR REPLACE PROCEDURE project.delete_unused_service(IN p_service bigint)
LANGUAGE plpgsql SECURITY INVOKER
AS $$
BEGIN
    IF EXISTS (SELECT FROM project.medical_order WHERE service_id = p_service) THEN
        RAISE EXCEPTION 'Услугу % уже назначали, удалить её нельзя', p_service USING ERRCODE = '23503';
    END IF;
    DELETE FROM project.service WHERE service_id = p_service;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Услуга % не найдена', p_service USING ERRCODE = 'P0002';
    END IF;
END;
$$;

CREATE OR REPLACE PROCEDURE project.nightly_maintenance(INOUT p_no_show integer DEFAULT NULL)
LANGUAGE plpgsql SECURITY INVOKER
AS $$
BEGIN
    UPDATE project.appointment SET status = 'no_show'
     WHERE status = 'scheduled' AND upper(planned_period) < clock_timestamp() - interval '1 hour';
    GET DIAGNOSTICS p_no_show = ROW_COUNT;
    REFRESH MATERIALIZED VIEW project.mv_monthly_stats;
END;
$$;

REVOKE EXECUTE ON PROCEDURE
    project.register_patient_with_card(text, text, text, date, text, text, text, text, bigint, text, text, text, text),
    project.reschedule_appointment(bigint, timestamptz, integer),
    project.delete_schedule_shift(bigint),
    project.hire_employee(text, text, text, text, text, bigint, text, text, numeric, text, text, date),
    project.generate_schedule(bigint, date, date, time, time, integer[], integer),
    project.cancel_appointment(bigint, text),
    project.complete_appointment(bigint, text, text, text, text, text, text),
    project.create_order(bigint, text, bigint, bigint, text, bigint),
    project.record_execution(bigint, bigint, bigint, text, text, bigint, bigint, text, bigint),
    project.grant_role(bigint, text, bigint),
    project.revoke_role(bigint, text, bigint),
    project.delete_unused_service(bigint),
    project.nightly_maintenance(integer)
FROM PUBLIC;

CREATE OR REPLACE FUNCTION project.set_card_number() RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.card_number IS NULL THEN
        NEW.card_number := 'MK-' || to_char(NEW.opened_on, 'YYYY') || '-' || lpad(NEW.card_id::text, 6, '0');
    END IF;
    RETURN NEW;
END;
$$;
CREATE OR REPLACE TRIGGER trg_card_number BEFORE INSERT ON project.medical_card
FOR EACH ROW EXECUTE FUNCTION project.set_card_number();

CREATE OR REPLACE FUNCTION project.check_discharge_open_orders() RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    v_open integer;
BEGIN
    IF OLD.discharged_at IS NULL AND NEW.discharged_at IS NOT NULL THEN
        SELECT count(*) INTO v_open FROM project.medical_order o JOIN project.order_execution e USING (order_id)
         WHERE o.hospitalization_id = NEW.hospitalization_id AND e.status = 'in_progress';
        IF v_open > 0 THEN
            RAISE EXCEPTION 'Выписка невозможна: незавершённых выполнений назначений - %', v_open USING ERRCODE = '23514';
        END IF;
    END IF;
    RETURN NEW;
END;
$$;
CREATE OR REPLACE TRIGGER trg_discharge_open_orders BEFORE UPDATE OF discharged_at ON project.hospitalization
FOR EACH ROW EXECUTE FUNCTION project.check_discharge_open_orders();

CREATE OR REPLACE FUNCTION project.check_one_visit_per_day() RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.status NOT IN ('cancelled','no_show') AND EXISTS (
        SELECT FROM project.appointment a
        JOIN project.work_assignment wa ON wa.work_id = a.doctor_work_id
        JOIN project.work_assignment wn ON wn.work_id = NEW.doctor_work_id
        WHERE a.card_id = NEW.card_id AND a.appointment_id <> NEW.appointment_id
          AND wa.employee_id = wn.employee_id AND a.status NOT IN ('cancelled','no_show')
          AND (a.planned_at AT TIME ZONE 'Europe/Moscow')::date = (NEW.planned_at AT TIME ZONE 'Europe/Moscow')::date) THEN
        RAISE EXCEPTION 'Пациент уже записан к этому врачу на %', to_char(NEW.planned_at, 'DD.MM.YYYY') USING ERRCODE = '23505';
    END IF;
    RETURN NEW;
END;
$$;
CREATE OR REPLACE TRIGGER trg_one_visit_per_day BEFORE INSERT OR UPDATE OF planned_at, doctor_work_id ON project.appointment
FOR EACH ROW EXECUTE FUNCTION project.check_one_visit_per_day();

CREATE OR REPLACE FUNCTION project.cancel_order_executions() RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF OLD.cancelled_at IS NULL AND NEW.cancelled_at IS NOT NULL THEN
        UPDATE project.order_execution
           SET status = 'cancelled', completed_at = NEW.cancelled_at,
               cancellation_reason = 'Назначение отменено: ' || NEW.cancellation_reason
         WHERE order_id = NEW.order_id AND status = 'in_progress';
    END IF;
    RETURN NULL;
END;
$$;
CREATE OR REPLACE TRIGGER trg_cancel_order_executions AFTER UPDATE OF cancelled_at ON project.medical_order
FOR EACH ROW EXECUTE FUNCTION project.cancel_order_executions();

CREATE OR REPLACE FUNCTION project.report_schedule_insert() RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    v_rows integer; v_doctors integer; v_from date; v_to date;
BEGIN
    SELECT count(*), count(DISTINCT work_id), min(started_at)::date, max(started_at)::date
      INTO v_rows, v_doctors, v_from, v_to FROM new_rows;
    IF v_rows > 0 THEN
        RAISE NOTICE 'Добавлено смен: % (ставок врачей: %), период % - %', v_rows, v_doctors, v_from, v_to;
    END IF;
    RETURN NULL;
END;
$$;
CREATE OR REPLACE TRIGGER trg_schedule_insert_report AFTER INSERT ON project.doctor_schedule
REFERENCING NEW TABLE AS new_rows
FOR EACH STATEMENT EXECUTE FUNCTION project.report_schedule_insert();

CREATE OR REPLACE FUNCTION project.report_table_ddl() RETURNS event_trigger
LANGUAGE plpgsql SET search_path = pg_catalog
AS $$
DECLARE
    ddl record;
BEGIN
    FOR ddl IN SELECT DISTINCT command_tag, object_identity FROM pg_event_trigger_ddl_commands()
               WHERE schema_name = 'project' AND NOT in_extension
    LOOP
        RAISE NOTICE 'Изменение структуры project: % %', ddl.command_tag, ddl.object_identity;
    END LOOP;
END;
$$;

CREATE OR REPLACE FUNCTION project.forbid_table_drop() RETURNS event_trigger
LANGUAGE plpgsql SET search_path = pg_catalog
AS $$
DECLARE
    obj record;
BEGIN
    IF current_setting('project.allow_drop', true) = 'on' THEN
        RETURN;
    END IF;
    FOR obj IN SELECT object_type, object_identity FROM pg_event_trigger_dropped_objects()
               WHERE schema_name = 'project' AND object_type = 'table' AND original
    LOOP
        RAISE EXCEPTION 'Удаление таблицы % запрещено', obj.object_identity;
    END LOOP;
END;
$$;

DO $$
BEGIN
    IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = current_user AND rolsuper) THEN
        RAISE NOTICE 'События (event trigger) пропущены: нужен суперпользователь';
        RETURN;
    END IF;
    IF NOT EXISTS (SELECT FROM pg_event_trigger WHERE evtname = 'project_report_table_ddl') THEN
        CREATE EVENT TRIGGER project_report_table_ddl ON ddl_command_end
        WHEN TAG IN ('CREATE TABLE', 'ALTER TABLE', 'CREATE VIEW', 'CREATE INDEX')
        EXECUTE FUNCTION project.report_table_ddl();
    END IF;
    IF NOT EXISTS (SELECT FROM pg_event_trigger WHERE evtname = 'project_forbid_table_drop') THEN
        CREATE EVENT TRIGGER project_forbid_table_drop ON sql_drop
        EXECUTE FUNCTION project.forbid_table_drop();
    END IF;
END;
$$;

DO $$
BEGIN
    IF EXISTS (SELECT FROM pg_extension WHERE extname = 'pg_cron') THEN
        EXECUTE $cron$SELECT cron.schedule('project_nightly_maintenance', '0 3 * * *', 'CALL project.nightly_maintenance()')$cron$;
    ELSE
        RAISE NOTICE 'pg_cron не установлен, ночное задание не создано';
    END IF;
END;
$$;

COMMIT;
