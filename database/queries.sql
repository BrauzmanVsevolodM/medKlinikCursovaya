SET search_path = project, public;
SET TIME ZONE 'Europe/Moscow';

-- Тема 1. Простые запросы с условием

-- 1.1 Пациенты, у которых фамилия начинается на «ив» без учёта регистра или оканчивается на «ова», родившиеся с 1960 по 1995 год и указавшие e-mail
SELECT surname, first_name, patronymic, birth_date, email
FROM patient
WHERE (surname ILIKE 'ив%' OR surname LIKE '%ова')
  AND birth_date BETWEEN DATE '1960-01-01' AND DATE '1995-12-31'
  AND email IS NOT NULL
ORDER BY surname, first_name;

-- 1.2 Приёмы за декабрь 2026 длительностью больше 20 минут, кроме отменённых и неявок, в жалобах которых встречается слово «боль»
SELECT appointment_id, planned_at, duration_minutes, status, complaints
FROM appointment
WHERE planned_at >= TIMESTAMPTZ '2026-12-01' AND planned_at < TIMESTAMPTZ '2027-01-01'
  AND duration_minutes > 20
  AND status NOT IN ('cancelled', 'no_show')
  AND complaints ~* 'бол'
ORDER BY planned_at;

-- 1.3 Диагнозы классов I (болезни системы кровообращения) и J (органов дыхания) с уточнённым кодом формата «буква + 2 цифры + точка + цифра», кроме неуточнённых «.9»
SELECT icd_code, name
FROM diagnosis
WHERE icd_code SIMILAR TO '[A-Z][0-9]{2}.[0-9]'
  AND left(icd_code, 1) IN ('I', 'J')
  AND icd_code NOT LIKE '%.9'
ORDER BY icd_code;

-- Тема 2. Скалярные подзапросы

-- 2.1 Завершённые приёмы, которые длились дольше среднего по всем завершённым приёмам
SELECT a.appointment_id, format_fio(p.surname, p.first_name, p.patronymic) AS patient,
       format_fio(e.surname, e.first_name, e.patronymic) AS doctor,
       round(extract(epoch FROM a.actual_completed_at - a.actual_started_at) / 60) AS minutes
FROM appointment a
JOIN medical_card c USING (card_id)
JOIN patient p USING (patient_id)
JOIN work_assignment w ON w.work_id = a.doctor_work_id
JOIN employee e ON e.employee_id = w.employee_id
WHERE a.status = 'completed'
  AND a.actual_completed_at - a.actual_started_at >
      (SELECT avg(actual_completed_at - actual_started_at) FROM appointment WHERE status = 'completed')
ORDER BY minutes DESC, a.appointment_id;

-- 2.2 Врачи с числом их приёмов и датой последнего завершённого приёма
SELECT format_fio(e.surname, e.first_name, e.patronymic) AS doctor, d.name AS department,
       (SELECT count(*) FROM appointment a WHERE a.doctor_work_id = w.work_id) AS appointments,
       (SELECT max(a.actual_completed_at)::date FROM appointment a
         WHERE a.doctor_work_id = w.work_id AND a.status = 'completed') AS last_visit
FROM work_assignment w
JOIN employee e USING (employee_id)
JOIN department d USING (department_id)
WHERE d.kind = 'outpatient'
ORDER BY appointments DESC;

-- 2.3 Последняя госпитализация каждого пациента
SELECT format_fio(p.surname, p.first_name, p.patronymic) AS patient, h.admitted_at, h.discharged_at, h.reason
FROM hospitalization h
JOIN medical_card c USING (card_id)
JOIN patient p USING (patient_id)
WHERE h.admitted_at = (SELECT max(h2.admitted_at) FROM hospitalization h2 WHERE h2.card_id = h.card_id)
ORDER BY h.admitted_at;

-- 2.4 Отделения, в которых госпитализаций больше, чем в среднем на одно стационарное отделение
SELECT d.name AS department, count(DISTINCT pl.hospitalization_id) AS hospitalizations
FROM placement pl
JOIN ward wd USING (ward_id)
JOIN department d USING (department_id)
GROUP BY d.name
HAVING count(DISTINCT pl.hospitalization_id) >
       (SELECT count(DISTINCT pl2.hospitalization_id)::numeric / count(DISTINCT wd2.department_id)
          FROM placement pl2 JOIN ward wd2 USING (ward_id));

-- 2.5 По каждому стационарному отделению: число палат и число пациентов сейчас
SELECT d.name AS department,
       (SELECT count(*) FROM ward wd WHERE wd.department_id = d.department_id) AS wards,
       (SELECT count(*) FROM current_inpatients ci WHERE ci.department_id = d.department_id) AS patients_now
FROM department d
WHERE d.kind = 'inpatient';

-- 2.6 Сотрудники, у которых суммарная доля ставок больше средней доли ставки по всем назначениям
SELECT format_fio(e.surname, e.first_name, e.patronymic) AS employee,
       (SELECT sum(w.employment_fraction) FROM work_assignment w
         WHERE w.employee_id = e.employee_id AND w.ended_at IS NULL) AS total_fraction
FROM employee e
WHERE (SELECT sum(w.employment_fraction) FROM work_assignment w WHERE w.employee_id = e.employee_id AND w.ended_at IS NULL)
      > (SELECT avg(employment_fraction) FROM work_assignment WHERE ended_at IS NULL)
ORDER BY total_fraction DESC;

-- 2.7 Услуги, которые назначают чаще, чем в среднем назначают услуги того же вида
SELECT s.kind, s.name, count(*) AS orders
FROM medical_order o
JOIN service s USING (service_id)
GROUP BY s.service_id, s.kind, s.name
HAVING count(*) > (SELECT count(*)::numeric / count(DISTINCT o2.service_id)
                     FROM medical_order o2 JOIN service s2 USING (service_id) WHERE s2.kind = s.kind)
ORDER BY s.kind, orders DESC;

-- 2.8 Роли приложения: число действующих пользователей, число разрешений и дата последней выдачи роли
SELECT r.code, r.name,
       (SELECT count(*) FROM account_role ar JOIN account a USING (account_id)
         WHERE ar.role_id = r.role_id AND ar.revoked_at IS NULL AND a.status = 'active') AS active_users,
       (SELECT count(*) FROM role_permission rp WHERE rp.role_id = r.role_id) AS permissions,
       (SELECT max(ar.granted_at)::date FROM account_role ar WHERE ar.role_id = r.role_id) AS last_granted
FROM role r
ORDER BY active_users DESC, r.code;

-- Тема 3. Табличные подзапросы

-- 3.1 Доля неявок по каждому врачу; врачи, у которых неявок больше 5 %
SELECT st.doctor, st.total, st.no_show, round(100.0 * st.no_show / st.total, 1) AS no_show_percent
FROM (SELECT format_fio(e.surname, e.first_name, e.patronymic) AS doctor,
             count(*) FILTER (WHERE a.planned_at < now()) AS total,
             count(*) FILTER (WHERE a.status = 'no_show') AS no_show
        FROM appointment a JOIN work_assignment w ON w.work_id = a.doctor_work_id JOIN employee e USING (employee_id)
       GROUP BY e.employee_id) AS st
WHERE st.total > 0 AND 100.0 * st.no_show / st.total > 5
ORDER BY no_show_percent DESC;

-- 3.2 Пациенты, которым ставился диагноз класса J (болезни органов дыхания)
SELECT format_fio(p.surname, p.first_name, p.patronymic) AS patient, c.card_number
FROM patient p JOIN medical_card c USING (patient_id)
WHERE c.card_id IN (SELECT a.card_id FROM appointment a
                    JOIN patient_diagnosis pd USING (appointment_id)
                    JOIN diagnosis dg USING (diagnosis_id)
                    WHERE dg.icd_code LIKE 'J%')
ORDER BY 1;

-- 3.3 Последний приём каждого пациента через сравнение пары столбцов
SELECT format_fio(p.surname, p.first_name, p.patronymic) AS patient, a.planned_at, a.status
FROM appointment a
JOIN medical_card c USING (card_id)
JOIN patient p USING (patient_id)
WHERE (a.card_id, a.planned_at) IN (SELECT card_id, max(planned_at) FROM appointment GROUP BY card_id)
ORDER BY a.planned_at DESC;

-- 3.4 Три последних завершённых приёма каждого пациента
SELECT format_fio(p.surname, p.first_name, p.patronymic) AS patient, last3.planned_at, last3.result
FROM patient p
JOIN medical_card c USING (patient_id)
JOIN LATERAL (SELECT a.planned_at, a.result FROM appointment a
              WHERE a.card_id = c.card_id AND a.status = 'completed'
              ORDER BY a.planned_at DESC LIMIT 3) AS last3 ON true
ORDER BY patient, last3.planned_at DESC;

-- 3.5 Врачи, у которых суммарное время приёмов за ноябрь больше, чем у кого-либо из врачей консультативно-диагностического отделения
SELECT format_fio(e.surname, e.first_name, e.patronymic) AS doctor, sum(a.duration_minutes) AS minutes
FROM appointment a
JOIN work_assignment w ON w.work_id = a.doctor_work_id
JOIN employee e USING (employee_id)
WHERE a.status = 'completed' AND a.planned_at >= DATE '2026-11-01' AND a.planned_at < DATE '2026-12-01'
GROUP BY e.employee_id
HAVING sum(a.duration_minutes) > ANY (
    SELECT sum(a2.duration_minutes) FROM appointment a2
    JOIN work_assignment w2 ON w2.work_id = a2.doctor_work_id
    JOIN department d2 USING (department_id)
    WHERE d2.name = 'Консультативно-диагностическое отделение' AND a2.status = 'completed'
      AND a2.planned_at >= DATE '2026-11-01' AND a2.planned_at < DATE '2026-12-01'
    GROUP BY w2.work_id)
ORDER BY minutes DESC;

-- 3.6 Возрастная структура пациентов по группам крови и резус-фактору
SELECT blood, count(*) AS patients, round(avg(age), 1) AS avg_age, min(age) AS youngest, max(age) AS oldest
FROM (SELECT c.blood_group || CASE c.rh WHEN 'positive' THEN '+' ELSE '-' END AS blood,
             patient_age(p.birth_date) AS age
        FROM medical_card c JOIN patient p USING (patient_id)
       WHERE c.blood_group IS NOT NULL) AS t
GROUP BY blood
ORDER BY blood;

-- 3.7 Хирурги, которые не назначали ни одной операции
SELECT format_fio(e.surname, e.first_name, e.patronymic) AS doctor, pos.name AS position
FROM work_assignment w
JOIN employee e USING (employee_id)
JOIN position pos USING (position_id)
WHERE pos.code IN ('SURGEON', 'HEAD_DOCTOR')
  AND w.work_id NOT IN (SELECT o.author_work_id FROM medical_order o JOIN service s USING (service_id)
                        WHERE s.kind = 'operation' AND o.author_work_id IS NOT NULL);

-- 3.8 Фактическая длительность приёмов в сравнении с нормативом по специальности
SELECT sp.name AS specialty, n.norm_minutes,
       round(avg(extract(epoch FROM a.actual_completed_at - a.actual_started_at) / 60), 1) AS fact_minutes
FROM appointment a
JOIN work_assignment w ON w.work_id = a.doctor_work_id
JOIN specialty sp ON sp.specialty_id = w.specialty_id
JOIN (VALUES ('Терапия', 20), ('Кардиология', 30), ('Неврология', 30), ('Хирургия', 20)) AS n(specialty, norm_minutes)
  ON n.specialty = sp.name
WHERE a.status = 'completed'
GROUP BY sp.name, n.norm_minutes;

-- 3.9 Для каждой палаты последний размещённый в ней пациент
SELECT d.name AS department, wd.number AS ward, last_p.patient, last_p.started_at, last_p.ended_at
FROM ward wd
JOIN department d USING (department_id)
LEFT JOIN LATERAL (SELECT format_fio(p.surname, p.first_name, p.patronymic) AS patient, pl.started_at, pl.ended_at
                   FROM placement pl JOIN hospitalization h USING (hospitalization_id)
                   JOIN medical_card c USING (card_id) JOIN patient p USING (patient_id)
                   WHERE pl.ward_id = wd.ward_id ORDER BY pl.started_at DESC LIMIT 1) AS last_p ON true
ORDER BY d.name, wd.number;

-- Тема 4. Подзапросы с кванторами

-- 4.1 Врачи, которые поставили хотя бы один подтверждённый диагноз
SELECT format_fio(e.surname, e.first_name, e.patronymic) AS doctor
FROM employee e
WHERE EXISTS (SELECT FROM patient_diagnosis pd JOIN work_assignment w ON w.work_id = pd.author_work_id
              WHERE w.employee_id = e.employee_id AND pd.confirmation = 'confirmed')
ORDER BY 1;

-- 4.2 Пациенты с медкартой, которые ни разу не записывались на приём
SELECT format_fio(p.surname, p.first_name, p.patronymic) AS patient, c.card_number, c.opened_on
FROM patient p JOIN medical_card c USING (patient_id)
WHERE NOT EXISTS (SELECT FROM appointment a WHERE a.card_id = c.card_id);

-- 4.3 Должности, которым разрешены все медицинские действия, связанные с лечением пациента (приём, диагноз, назначение, ведение в стационаре)
SELECT pos.name
FROM position pos
WHERE NOT EXISTS (
    SELECT FROM medical_action ma
    WHERE ma.action_code IN ('consultation', 'diagnose', 'order', 'attend')
      AND NOT EXISTS (SELECT FROM position_action pa
                      WHERE pa.position_id = pos.position_id AND pa.action_code = ma.action_code));

-- 4.4 Пациенты, у которых все выполнения назначений завершены (и есть хотя бы одно выполнение)
SELECT format_fio(p.surname, p.first_name, p.patronymic) AS patient
FROM patient p JOIN medical_card c USING (patient_id)
WHERE EXISTS (SELECT FROM medical_order o JOIN order_execution e USING (order_id) WHERE order_card(o.order_id) = c.card_id)
  AND 'completed' = ALL (SELECT e.status FROM medical_order o JOIN order_execution e USING (order_id)
                         WHERE order_card(o.order_id) = c.card_id)
ORDER BY 1;

-- 4.5 Врач (врачи) с наибольшим числом завершённых приёмов
SELECT format_fio(e.surname, e.first_name, e.patronymic) AS doctor, count(*) AS completed
FROM appointment a JOIN work_assignment w ON w.work_id = a.doctor_work_id JOIN employee e USING (employee_id)
WHERE a.status = 'completed'
GROUP BY e.employee_id
HAVING count(*) >= ALL (SELECT count(*) FROM appointment a2 JOIN work_assignment w2 ON w2.work_id = a2.doctor_work_id
                        WHERE a2.status = 'completed' GROUP BY w2.employee_id);

-- 4.6 Пациенты с аллергией, которым назначалась операция (группа риска)
SELECT format_fio(p.surname, p.first_name, p.patronymic) AS patient,
       (SELECT string_agg(al.name, ', ') FROM patient_allergy pa JOIN allergen al USING (allergen_id) WHERE pa.card_id = c.card_id) AS allergies
FROM patient p JOIN medical_card c USING (patient_id)
WHERE EXISTS (SELECT FROM patient_allergy pa WHERE pa.card_id = c.card_id)
  AND EXISTS (SELECT FROM medical_order o JOIN service s USING (service_id)
              WHERE s.kind = 'operation' AND order_card(o.order_id) = c.card_id);

-- 4.7 Отделения без заведующего и палаты, в которых никто никогда не лежал
SELECT 'Отделение без заведующего' AS finding, d.name AS object
FROM department d
WHERE NOT EXISTS (SELECT FROM department_head h WHERE h.department_id = d.department_id AND h.ended_at IS NULL)
UNION ALL
SELECT 'Палата без пациентов', d.name || ', палата ' || wd.number
FROM ward wd JOIN department d USING (department_id)
WHERE NOT EXISTS (SELECT FROM placement pl WHERE pl.ward_id = wd.ward_id);

-- 4.8 Роли, у которых есть все разрешения на работу с пациентами (patient.%)
SELECT r.code, r.name
FROM role r
WHERE NOT EXISTS (
    SELECT FROM permission pm
    WHERE pm.code LIKE 'patient.%'
      AND NOT EXISTS (SELECT FROM role_permission rp WHERE rp.role_id = r.role_id AND rp.permission_id = pm.permission_id));

-- 4.9 Исследования, выполнявшиеся хотя бы в одном из диагностических отделений
SELECT DISTINCT s.name
FROM order_execution e
JOIN medical_order o USING (order_id)
JOIN service s USING (service_id)
WHERE s.kind = 'study'
  AND e.department_id = ANY (SELECT department_id FROM department WHERE kind = 'diagnostic')
ORDER BY 1;

-- Тема 5. Множественные операции

-- 5.1 Лента событий пациента Михайлова Н. П.: приёмы, госпитализации и исследования
SELECT a.planned_at AS event_at, 'Приём' AS event, coalesce(a.result, 'статус: ' || a.status) AS details
FROM appointment a JOIN medical_card c USING (card_id) JOIN patient p USING (patient_id)
WHERE p.oms_number = '7801100000000108'
UNION ALL
SELECT h.admitted_at, 'Госпитализация', h.reason
FROM hospitalization h JOIN medical_card c USING (card_id) JOIN patient p USING (patient_id)
WHERE p.oms_number = '7801100000000108'
UNION ALL
SELECT e.started_at, 'Исследование', s.name || ': ' || coalesce(st.conclusion, 'в работе')
FROM order_execution e JOIN study st USING (execution_id) JOIN medical_order o USING (order_id)
JOIN service s USING (service_id) JOIN medical_card c ON c.card_id = order_card(o.order_id)
JOIN patient p USING (patient_id)
WHERE p.oms_number = '7801100000000108'
ORDER BY event_at;

-- 5.2 Сотрудники, которые вели приём или были лечащим врачом (без повторов)
SELECT format_fio(e.surname, e.first_name, e.patronymic) AS doctor, 'вёл приём' AS work
FROM appointment a JOIN work_assignment w ON w.work_id = a.doctor_work_id JOIN employee e USING (employee_id)
UNION
SELECT format_fio(e.surname, e.first_name, e.patronymic), 'лечащий врач в стационаре'
FROM attending_physician ap JOIN work_assignment w ON w.work_id = ap.doctor_work_id JOIN employee e USING (employee_id)
ORDER BY doctor;

-- 5.3 Пациенты, которые были и на амбулаторном приёме, и в стационаре
SELECT format_fio(p.surname, p.first_name, p.patronymic) AS patient, c.card_number
FROM appointment a JOIN medical_card c USING (card_id) JOIN patient p USING (patient_id) WHERE a.status = 'completed'
INTERSECT
SELECT format_fio(p.surname, p.first_name, p.patronymic), c.card_number
FROM hospitalization h JOIN medical_card c USING (card_id) JOIN patient p USING (patient_id)
ORDER BY patient;

-- 5.4 Врачи, у которых есть смены на неделе 21-26.12.2026, но нет ни одной записи на эту неделю
SELECT format_fio(e.surname, e.first_name, e.patronymic) AS doctor, d.name AS department
FROM doctor_schedule s JOIN work_assignment w USING (work_id) JOIN employee e USING (employee_id) JOIN department d USING (department_id)
WHERE s.started_at >= DATE '2026-12-21' AND s.started_at < DATE '2026-12-27'
EXCEPT
SELECT format_fio(e.surname, e.first_name, e.patronymic), d.name
FROM appointment a JOIN work_assignment w ON w.work_id = a.doctor_work_id JOIN employee e USING (employee_id) JOIN department d USING (department_id)
WHERE a.planned_at >= DATE '2026-12-21' AND a.planned_at < DATE '2026-12-27' AND a.status <> 'cancelled';

-- 5.5 Единый телефонный справочник пациентов и сотрудников
SELECT format_fio(surname, first_name, patronymic) AS person, 'Пациент' AS kind, phone FROM patient WHERE phone IS NOT NULL
UNION
SELECT format_fio(e.surname, e.first_name, e.patronymic), 'Сотрудник: ' || d.name, e.phone
FROM employee e JOIN work_assignment w USING (employee_id) JOIN department d USING (department_id)
WHERE e.phone IS NOT NULL AND w.ended_at IS NULL
ORDER BY person;

-- 5.6 Разрешения, которые есть у роли «Врач», но нет у роли «Медицинская сестра»
SELECT pm.code, pm.name FROM role_permission rp JOIN role r USING (role_id) JOIN permission pm USING (permission_id) WHERE r.code = 'DOCTOR'
EXCEPT
SELECT pm.code, pm.name FROM role_permission rp JOIN role r USING (role_id) JOIN permission pm USING (permission_id) WHERE r.code = 'NURSE';

-- 5.7 Сотрудники, которые и вели приёмы, и участвовали в выполнении назначений
SELECT format_fio(e.surname, e.first_name, e.patronymic) FROM appointment a
JOIN work_assignment w ON w.work_id = a.doctor_work_id JOIN employee e USING (employee_id)
INTERSECT
SELECT format_fio(e.surname, e.first_name, e.patronymic) FROM execution_participant ep
JOIN work_assignment w ON w.work_id = ep.work_id JOIN employee e USING (employee_id);

-- 5.8 Общая нагрузка отделения: приёмы и выполнения назначений одним списком, затем итог
SELECT department, sum(cnt) FILTER (WHERE source = 'Приём') AS appointments,
       sum(cnt) FILTER (WHERE source = 'Выполнение') AS executions, sum(cnt) AS total
FROM (SELECT d.name AS department, 'Приём' AS source, count(*) AS cnt
        FROM appointment a JOIN work_assignment w ON w.work_id = a.doctor_work_id JOIN department d USING (department_id)
       WHERE a.status = 'completed' GROUP BY d.name
      UNION ALL
      SELECT d.name, 'Выполнение', count(*)
        FROM order_execution e JOIN department d USING (department_id)
       WHERE e.status = 'completed' GROUP BY d.name) AS t
GROUP BY department
ORDER BY total DESC;

-- Тема 6. Вынесенные подзапросы WITH

-- 6.1 Загрузка врачей за ноябрь: часы по расписанию, минуты приёмов, процент загрузки
WITH schedule_hours AS (
    SELECT work_id, sum(extract(epoch FROM ended_at - started_at)) / 3600 AS hours
    FROM doctor_schedule WHERE started_at >= DATE '2026-11-01' AND started_at < DATE '2026-12-01'
    GROUP BY work_id
), booked AS (
    SELECT doctor_work_id AS work_id, sum(duration_minutes) AS minutes
    FROM appointment
    WHERE status NOT IN ('cancelled', 'no_show') AND planned_at >= DATE '2026-11-01' AND planned_at < DATE '2026-12-01'
    GROUP BY doctor_work_id
)
SELECT format_fio(e.surname, e.first_name, e.patronymic) AS doctor, round(sh.hours) AS hours,
       coalesce(b.minutes, 0) AS minutes, round(100 * coalesce(b.minutes, 0) / (sh.hours * 60), 1) AS load_percent
FROM schedule_hours sh
JOIN work_assignment w USING (work_id)
JOIN employee e USING (employee_id)
LEFT JOIN booked b USING (work_id)
ORDER BY load_percent DESC;

-- 6.2 Средняя длительность госпитализации по отделениям и отклонение от средней по больнице
WITH stays AS (
    SELECT h.hospitalization_id, stay_days(h.hospitalization_id) AS days,
           (SELECT wd.department_id FROM placement pl JOIN ward wd USING (ward_id)
             WHERE pl.hospitalization_id = h.hospitalization_id ORDER BY pl.started_at LIMIT 1) AS department_id
    FROM hospitalization h WHERE h.discharged_at IS NOT NULL
)
SELECT d.name, round(avg(s.days), 1) AS avg_days,
       round(avg(s.days) - (SELECT avg(days) FROM stays), 1) AS deviation
FROM stays s JOIN department d USING (department_id)
GROUP BY d.name;

-- 6.3 То же, что 6.1, с явным указанием материализации CTE
EXPLAIN (COSTS OFF)
WITH booked AS MATERIALIZED (
    SELECT doctor_work_id, count(*) AS cnt FROM appointment GROUP BY doctor_work_id
)
SELECT format_fio(e.surname, e.first_name, e.patronymic), b.cnt
FROM booked b JOIN work_assignment w ON w.work_id = b.doctor_work_id JOIN employee e USING (employee_id)
WHERE b.doctor_work_id = (SELECT min(work_id) FROM work_assignment);

EXPLAIN (COSTS OFF)
WITH booked AS NOT MATERIALIZED (
    SELECT doctor_work_id, count(*) AS cnt FROM appointment GROUP BY doctor_work_id
)
SELECT format_fio(e.surname, e.first_name, e.patronymic), b.cnt
FROM booked b JOIN work_assignment w ON w.work_id = b.doctor_work_id JOIN employee e USING (employee_id)
WHERE b.doctor_work_id = (SELECT min(work_id) FROM work_assignment);

-- 6.4 Цепочка CTE: возраст -> возрастная группа -> распределение основных диагнозов по группам
WITH ages AS (
    SELECT c.card_id, patient_age(p.birth_date) AS age FROM medical_card c JOIN patient p USING (patient_id)
), groups AS (
    SELECT card_id, CASE WHEN age < 18 THEN '0-17' WHEN age < 45 THEN '18-44' WHEN age < 65 THEN '45-64' ELSE '65+' END AS age_group
    FROM ages
), diags AS (
    SELECT g.age_group, dg.icd_code, dg.name
    FROM groups g JOIN appointment a USING (card_id)
    JOIN patient_diagnosis pd USING (appointment_id) JOIN diagnosis dg USING (diagnosis_id)
    WHERE pd.kind = 'primary' AND pd.voided_at IS NULL
)
SELECT age_group, icd_code, name, count(*) AS cases
FROM diags GROUP BY age_group, icd_code, name
ORDER BY age_group, cases DESC;

-- 6.5 Регистрация пациента с картой одним оператором
BEGIN;
WITH new_patient AS (
    INSERT INTO patient (surname, first_name, birth_date, sex)
    VALUES ('Демонстрационный', 'Пациент', DATE '2000-01-01', 'unknown')
    RETURNING patient_id
), new_card AS (
    INSERT INTO medical_card (patient_id) SELECT patient_id FROM new_patient
    RETURNING card_id, card_number, patient_id
)
SELECT * FROM new_card;
ROLLBACK;

-- 6.6 Отчёт по назначениям по видам услуг: назначено, выполнено, отменено, ещё не начато
WITH orders AS (
    SELECT o.order_id, s.kind, os.status FROM medical_order o JOIN service s USING (service_id) JOIN order_summary os USING (order_id)
), totals AS (
    SELECT kind, count(*) AS ordered,
           count(*) FILTER (WHERE status = 'has_results') AS done,
           count(*) FILTER (WHERE status = 'cancelled') AS cancelled,
           count(*) FILTER (WHERE status = 'pending') AS pending,
           count(*) FILTER (WHERE status = 'in_progress') AS in_progress
    FROM orders GROUP BY kind
)
SELECT kind, ordered, done, cancelled, pending, in_progress, round(100.0 * done / ordered, 1) AS done_percent
FROM totals ORDER BY ordered DESC;

-- Тема 7. Агрегатные функции, группировка, отбор групп

-- 7.1 По каждому врачу: всего приёмов, завершено, отменено, неявки; только врачи с 30 и более приёмами
SELECT format_fio(e.surname, e.first_name, e.patronymic) AS doctor, count(*) AS total,
       count(*) FILTER (WHERE a.status = 'completed') AS completed,
       count(*) FILTER (WHERE a.status = 'cancelled') AS cancelled,
       count(*) FILTER (WHERE a.status = 'no_show') AS no_show
FROM appointment a JOIN work_assignment w ON w.work_id = a.doctor_work_id JOIN employee e USING (employee_id)
GROUP BY e.employee_id
HAVING count(*) >= 30
ORDER BY total DESC;

-- 7.2 Средний, минимальный и максимальный возраст пациентов по классам диагнозов (не менее 3 пациентов)
SELECT left(dg.icd_code, 1) AS icd_class, count(DISTINCT p.patient_id) AS patients,
       round(avg(patient_age(p.birth_date)), 1) AS avg_age,
       min(patient_age(p.birth_date)) AS min_age, max(patient_age(p.birth_date)) AS max_age
FROM patient_diagnosis pd
JOIN diagnosis dg USING (diagnosis_id)
JOIN medical_card c ON c.card_id = context_card(pd.appointment_id, pd.hospitalization_id)
JOIN patient p USING (patient_id)
GROUP BY left(dg.icd_code, 1)
HAVING count(DISTINCT p.patient_id) >= 3
ORDER BY icd_class;

-- 7.3 Число завершённых приёмов по отделениям и врачам с промежуточными и общим итогом
SELECT CASE WHEN GROUPING(d.name) = 1 THEN 'ВСЕГО' ELSE d.name END AS department,
       CASE WHEN GROUPING(e.surname) = 1 AND GROUPING(d.name) = 0 THEN 'Итого по отделению' ELSE e.surname END AS doctor,
       count(*) AS completed
FROM appointment a JOIN work_assignment w ON w.work_id = a.doctor_work_id
JOIN employee e USING (employee_id) JOIN department d USING (department_id)
WHERE a.status = 'completed'
GROUP BY ROLLUP (d.name, e.surname)
ORDER BY GROUPING(d.name), d.name, GROUPING(e.surname), e.surname;

-- 7.4 Диагнозы пациента одной строкой и аллергены массивом
SELECT format_fio(p.surname, p.first_name, p.patronymic) AS patient,
       string_agg(DISTINCT dg.icd_code, ', ' ORDER BY dg.icd_code) AS diagnoses,
       (SELECT array_agg(al.name ORDER BY al.name) FROM patient_allergy pa JOIN allergen al USING (allergen_id)
         WHERE pa.card_id = c.card_id) AS allergens
FROM patient p JOIN medical_card c USING (patient_id)
JOIN appointment a USING (card_id)
JOIN patient_diagnosis pd USING (appointment_id)
JOIN diagnosis dg USING (diagnosis_id)
GROUP BY p.patient_id, c.card_id
ORDER BY patient;

-- 7.5 Госпитализации по отделению поступления, по исходу и общий итог
SELECT CASE WHEN GROUPING(d.name) = 1 THEN 'все отделения' ELSE d.name END AS department,
       CASE WHEN GROUPING(h.outcome) = 1 THEN 'все исходы' ELSE coalesce(h.outcome, 'ещё в стационаре') END AS outcome,
       count(*) AS hospitalizations
FROM hospitalization h
JOIN placement pl ON pl.hospitalization_id = h.hospitalization_id AND pl.started_at = h.admitted_at
JOIN ward wd USING (ward_id) JOIN department d USING (department_id)
GROUP BY GROUPING SETS ((d.name), (h.outcome), ())
ORDER BY GROUPING(d.name), d.name, GROUPING(h.outcome), h.outcome;

-- 7.6 Приёмы по специальности и статусу со всеми итогами
SELECT coalesce(sp.name, 'Все специальности') AS specialty, coalesce(a.status, 'Все статусы') AS status, count(*)
FROM appointment a JOIN work_assignment w ON w.work_id = a.doctor_work_id JOIN specialty sp USING (specialty_id)
GROUP BY CUBE (sp.name, a.status)
ORDER BY sp.name NULLS LAST, a.status NULLS LAST;

-- 7.7 Активность в журнале аудита: число операций по таблицам и видам, только таблицы с 50+ изменениями
SELECT l.table_name, count(*) AS total,
       count(*) FILTER (WHERE l.operation = 'INSERT') AS inserts,
       count(*) FILTER (WHERE l.operation = 'UPDATE') AS updates,
       count(*) FILTER (WHERE l.operation = 'DELETE') AS deletes,
       count(DISTINCT l.transaction_id) AS transactions,
       min(l.happened_at)::date AS first_change
FROM audit_log l
LEFT JOIN account a ON a.account_id = l.actor_account_id
GROUP BY l.table_name
HAVING count(*) >= 50
ORDER BY total DESC;

-- 7.8 Отделения: все ли палаты на одном этаже и есть ли сейчас свободные палаты
SELECT d.name, count(*) AS wards, bool_and(wd.floor = (SELECT min(floor) FROM ward x WHERE x.department_id = d.department_id)) AS one_floor,
       bool_or(NOT EXISTS (SELECT FROM current_inpatients ci WHERE ci.ward_id = wd.ward_id)) AS has_free_ward
FROM ward wd JOIN department d USING (department_id)
GROUP BY d.department_id, d.name;

-- 7.9 Медиана и мода длительности завершённых приёмов по специальностям
SELECT sp.name AS specialty,
       percentile_cont(0.5) WITHIN GROUP (ORDER BY extract(epoch FROM a.actual_completed_at - a.actual_started_at) / 60) AS median_minutes,
       mode() WITHIN GROUP (ORDER BY a.duration_minutes) AS typical_planned_minutes
FROM appointment a JOIN work_assignment w ON w.work_id = a.doctor_work_id JOIN specialty sp USING (specialty_id)
WHERE a.status = 'completed'
GROUP BY sp.name;

-- Тема 8. Многотабличные запросы

-- 8.1 Расписание приёмов на 15.12.2026: время, пациент, врач, должность, специальность, отделение, корпус и его адрес
SELECT to_char(a.planned_at, 'HH24:MI') AS time, format_fio(p.surname, p.first_name, p.patronymic) AS patient,
       format_fio(e.surname, e.first_name, e.patronymic) AS doctor, pos.name AS position, sp.name AS specialty,
       d.name AS department, b.name AS building, ad.street || ', ' || ad.house AS address, ct.name AS city
FROM appointment a
INNER JOIN medical_card c ON c.card_id = a.card_id
INNER JOIN patient p ON p.patient_id = c.patient_id
INNER JOIN work_assignment w ON w.work_id = a.doctor_work_id
INNER JOIN employee e ON e.employee_id = w.employee_id
INNER JOIN position pos ON pos.position_id = w.position_id
INNER JOIN specialty sp ON sp.specialty_id = w.specialty_id
INNER JOIN department d ON d.department_id = w.department_id
INNER JOIN building b ON b.building_id = d.building_id
INNER JOIN address ad ON ad.address_id = b.address_id
INNER JOIN city ct ON ct.city_id = ad.city_id
WHERE a.planned_at::date = DATE '2026-12-15' AND a.status = 'scheduled'
ORDER BY a.planned_at;

-- 8.2 Все палаты с текущими пациентами, включая пустые
SELECT d.name AS department, wd.number AS ward, wd.purpose,
       coalesce(format_fio(p.surname, p.first_name, p.patronymic), 'свободна') AS patient
FROM ward wd
JOIN department d ON d.department_id = wd.department_id
LEFT JOIN current_inpatients ci ON ci.ward_id = wd.ward_id
LEFT JOIN medical_card c ON c.card_id = ci.card_id
LEFT JOIN patient p ON p.patient_id = c.patient_id
ORDER BY d.name, wd.number;

-- 8.3 Сверка «ставка врача по специальности <-> сертификат»: ставки без сертификата и сертификаты без ставки
SELECT coalesce(format_fio(e1.surname, e1.first_name, e1.patronymic), format_fio(e2.surname, e2.first_name, e2.patronymic)) AS employee,
       coalesce(s1.name, s2.name) AS specialty,
       CASE WHEN q.qualification_id IS NULL THEN 'ставка без сертификата'
            WHEN w.work_id IS NULL THEN 'сертификат без ставки' ELSE 'совпадает' END AS check_result
FROM (SELECT * FROM work_assignment WHERE specialty_id IS NOT NULL) w
FULL JOIN (SELECT * FROM qualification qq
           WHERE EXISTS (SELECT FROM work_assignment x WHERE x.employee_id = qq.employee_id AND x.specialty_id IS NOT NULL)) q
       ON q.employee_id = w.employee_id AND q.specialty_id = w.specialty_id
LEFT JOIN employee e1 ON e1.employee_id = w.employee_id
LEFT JOIN employee e2 ON e2.employee_id = q.employee_id
LEFT JOIN specialty s1 ON s1.specialty_id = w.specialty_id
LEFT JOIN specialty s2 ON s2.specialty_id = q.specialty_id
ORDER BY check_result, employee;

-- 8.4 Переводы пациентов: из какой палаты и отделения в какую
SELECT format_fio(p.surname, p.first_name, p.patronymic) AS patient, pl1.ended_at AS transferred_at,
       d1.name || ', ' || w1.number AS from_ward, d2.name || ', ' || w2.number AS to_ward
FROM placement pl1
JOIN placement pl2 ON pl2.hospitalization_id = pl1.hospitalization_id AND pl2.started_at = pl1.ended_at
JOIN ward w1 ON w1.ward_id = pl1.ward_id JOIN department d1 ON d1.department_id = w1.department_id
JOIN ward w2 ON w2.ward_id = pl2.ward_id JOIN department d2 ON d2.department_id = w2.department_id
JOIN hospitalization h ON h.hospitalization_id = pl1.hospitalization_id
JOIN medical_card c ON c.card_id = h.card_id JOIN patient p ON p.patient_id = c.patient_id
ORDER BY transferred_at;

-- 8.5 Матрица «отделение-исполнитель × вид услуги» с нулями
SELECT d.name AS department, k.kind, count(e.execution_id) AS executions
FROM department d
CROSS JOIN (SELECT DISTINCT kind FROM service) k
LEFT JOIN (order_execution e JOIN medical_order o USING (order_id) JOIN service s USING (service_id))
       ON e.department_id = d.department_id AND s.kind = k.kind
WHERE d.kind IN ('outpatient', 'inpatient', 'diagnostic')
GROUP BY d.name, k.kind
ORDER BY d.name, k.kind;

-- 8.6 Полная цепочка назначения: пациент -> карта -> приём -> назначение -> услуга -> выполнение -> исследование -> участники -> роль участника (10 таблиц)
SELECT format_fio(p.surname, p.first_name, p.patronymic) AS patient, c.card_number, a.planned_at::date AS visit,
       s.name AS service, e.started_at::date AS executed, st.conclusion,
       er.name AS participant_role, format_fio(em.surname, em.first_name, em.patronymic) AS participant
FROM patient p
JOIN medical_card c ON c.patient_id = p.patient_id
JOIN appointment a ON a.card_id = c.card_id
JOIN medical_order o ON o.appointment_id = a.appointment_id
JOIN service s ON s.service_id = o.service_id
JOIN order_execution e ON e.order_id = o.order_id
JOIN study st ON st.execution_id = e.execution_id
JOIN execution_participant ep ON ep.execution_id = e.execution_id
JOIN execution_role er ON er.role_code = ep.role_code
JOIN work_assignment w ON w.work_id = ep.work_id
JOIN employee em ON em.employee_id = w.employee_id
WHERE p.oms_number = '7801100000000103'
ORDER BY visit, service, participant_role;

-- 8.7 Оргструктура: организация -> корпус -> адрес -> город -> страна -> отделение -> число палат (7 таблиц)
SELECT o.name AS organization, b.name AS building, ad.street || ', ' || ad.house || coalesce(', корп. ' || ad.building, '') AS address,
       ct.name AS city, co.name AS country, d.name AS department, d.kind, count(wd.ward_id) AS wards
FROM organization o
JOIN building b ON b.organization_id = o.organization_id
JOIN address ad ON ad.address_id = b.address_id
JOIN city ct ON ct.city_id = ad.city_id
JOIN country co ON co.country_code = ct.country_code
JOIN department d ON d.building_id = b.building_id
LEFT JOIN ward wd ON wd.department_id = d.department_id
GROUP BY o.name, b.name, address, ct.name, co.name, d.name, d.kind
ORDER BY building, department;

-- 8.8 Права пользователей: учётная запись -> роли -> разрешения, с ФИО сотрудника или пациента
SELECT a.login, coalesce(format_fio(e.surname, e.first_name, e.patronymic), format_fio(p.surname, p.first_name, p.patronymic)) AS owner,
       r.name AS role, string_agg(pm.code, ', ' ORDER BY pm.code) AS permissions
FROM account a
LEFT JOIN employee e ON e.employee_id = a.employee_id
LEFT JOIN patient p ON p.patient_id = a.patient_id
JOIN account_role ar ON ar.account_id = a.account_id AND ar.revoked_at IS NULL
JOIN role r ON r.role_id = ar.role_id
JOIN role_permission rp ON rp.role_id = r.role_id
JOIN permission pm ON pm.permission_id = rp.permission_id
WHERE a.status = 'active'
GROUP BY a.login, owner, r.name
ORDER BY a.login;

-- 8.9 Стационар сейчас: пациент, палата, отделение, лечащий врач, основной диагноз (8 таблиц)
SELECT format_fio(p.surname, p.first_name, p.patronymic) AS patient, wd.number AS ward, d.name AS department,
       format_fio(em.surname, em.first_name, em.patronymic) AS attending, dg.icd_code || ' ' || dg.name AS diagnosis,
       h.admitted_at::date
FROM hospitalization h
JOIN medical_card c ON c.card_id = h.card_id
JOIN patient p ON p.patient_id = c.patient_id
JOIN placement pl ON pl.hospitalization_id = h.hospitalization_id AND pl.ended_at IS NULL
JOIN ward wd ON wd.ward_id = pl.ward_id
JOIN department d ON d.department_id = wd.department_id
JOIN attending_physician ap ON ap.hospitalization_id = h.hospitalization_id AND ap.ended_at IS NULL
JOIN work_assignment w ON w.work_id = ap.doctor_work_id
JOIN employee em ON em.employee_id = w.employee_id
LEFT JOIN patient_diagnosis pd ON pd.hospitalization_id = h.hospitalization_id AND pd.kind = 'primary' AND pd.voided_at IS NULL
LEFT JOIN diagnosis dg ON dg.diagnosis_id = pd.diagnosis_id
WHERE h.discharged_at IS NULL;

-- 8.10 Заведующие отделениями и их ставки, включая отделения без заведующего
SELECT d.name AS department, d.kind, format_fio(e.surname, e.first_name, e.patronymic) AS head,
       h.started_at::date AS head_since, w.employment_fraction
FROM department d
LEFT JOIN department_head h USING (department_id)
LEFT JOIN work_assignment w USING (work_id)
LEFT JOIN employee e USING (employee_id)
ORDER BY head NULLS LAST, d.name;

-- Тема 9. Функции для строк, дат, преобразования типов

-- 9.1 Пациенты с лечащими врачами: ФИО полностью и инициалами, маска полиса, телефон только цифрами, длина фамилии, форматированная строка
SELECT concat_ws(' ', upper(p.surname), initcap(p.first_name), p.patronymic) AS full_name,
       p.surname || ' ' || left(p.first_name, 1) || '.' || coalesce(left(p.patronymic, 1) || '.', '') AS short_name,
       overlay(p.oms_number PLACING repeat('*', 12) FROM 1 FOR 12) AS oms_masked,
       regexp_replace(p.phone, '[^0-9]', '', 'g') AS phone_digits,
       length(p.surname) AS surname_length,
       format('%s, %s г. р., врач: %s', p.surname, extract(year FROM p.birth_date), format_fio(e.surname, e.first_name, e.patronymic)) AS card_line
FROM patient p
JOIN medical_card c USING (patient_id)
JOIN hospitalization h USING (card_id)
JOIN attending_physician ap USING (hospitalization_id)
JOIN work_assignment w ON w.work_id = ap.doctor_work_id
JOIN employee e ON e.employee_id = w.employee_id
ORDER BY p.surname;

-- 9.2 Приёмы декабря: возраст пациента, день недели по-русски, номер недели, час, месяц, длительность госпитализаций пациента
SELECT format_fio(p.surname, p.first_name, p.patronymic) AS patient,
       age(current_date, p.birth_date) AS exact_age,
       (ARRAY['понедельник','вторник','среда','четверг','пятница','суббота','воскресенье'])[extract(isodow FROM a.planned_at)::int] AS weekday,
       to_char(a.planned_at, 'DD.MM.YYYY HH24:MI') AS visit_text,
       extract(week FROM a.planned_at) AS week_no,
       date_part('hour', a.planned_at AT TIME ZONE 'Europe/Moscow') AS hour_msk,
       date_trunc('month', a.planned_at)::date AS month,
       a.planned_at + make_interval(mins => a.duration_minutes) AS planned_end,
       (SELECT justify_interval(sum(coalesce(h.discharged_at, now()) - h.admitted_at)) FROM hospitalization h WHERE h.card_id = c.card_id) AS hospital_time
FROM appointment a JOIN medical_card c USING (card_id) JOIN patient p USING (patient_id)
WHERE a.planned_at >= DATE '2026-12-01' AND a.status = 'completed'
ORDER BY a.planned_at
LIMIT 20;

-- 9.3 Ставки сотрудников: доля в процентах, стаж в годах, пустые значения заменены, «нет данных» вместо 0
SELECT format_fio(e.surname, e.first_name, e.patronymic) AS employee,
       to_char(w.employment_fraction * 100, 'FM990') || ' %' AS fraction,
       CAST(extract(year FROM age(coalesce(w.ended_at, now()), w.started_at)) AS integer) AS years,
       coalesce(sp.name, '-') AS specialty,
       coalesce(e.phone, 'нет телефона') AS phone,
       nullif(w.employment_fraction, 1.00) AS not_full_rate,
       greatest(w.started_at, TIMESTAMPTZ '2025-01-01')::date AS counted_from,
       CASE WHEN w.ended_at IS NULL THEN 'работает' ELSE 'уволен ' || to_char(w.ended_at, 'DD.MM.YYYY') END AS state,
       w.employment_fraction::text::numeric(4, 2) AS fraction_numeric
FROM work_assignment w JOIN employee e USING (employee_id) LEFT JOIN specialty sp USING (specialty_id)
ORDER BY years DESC;

-- 9.4 Журнал изменений: кто, когда и какие поля изменил в выполнениях назначений
SELECT l.happened_at, l.database_login, coalesce(a.login, '-') AS account, l.table_name,
       l.new_row ->> 'execution_id' AS execution_id, n.key AS field,
       l.old_row ->> n.key AS old_value, left(n.value, 60) AS new_value
FROM audit_log l
LEFT JOIN account a ON a.account_id = l.actor_account_id
CROSS JOIN LATERAL jsonb_each_text(l.new_row) AS n
WHERE l.table_name = 'order_execution' AND l.operation = 'UPDATE'
  AND n.value IS DISTINCT FROM l.old_row ->> n.key
ORDER BY l.happened_at DESC
LIMIT 30;

-- 9.5 Адреса пациентов: улица без типа, номер дома, первое слово, номер палаты с ведущими нулями
SELECT format_fio(p.surname, p.first_name, p.patronymic) AS patient, ct.name AS city,
       ad.street, split_part(ad.street, ' ', 1) AS first_word,
       trim(replace(replace(ad.street, 'улица', ''), 'проспект', '')) AS street_name,
       strpos(ad.street, 'проспект') > 0 AS is_prospect,
       (string_to_array(ad.street, ' '))[array_length(string_to_array(ad.street, ' '), 1)] AS last_word,
       ct.name || ', ' || ad.street || ', д. ' || ad.house || coalesce(', кв. ' || ad.apartment, '') AS full_address,
       lpad(wd.number, 5, '0') AS ward_code
FROM patient p
JOIN address ad USING (address_id)
JOIN city ct USING (city_id)
LEFT JOIN medical_card c ON c.patient_id = p.patient_id
LEFT JOIN current_inpatients ci ON ci.card_id = c.card_id
LEFT JOIN ward wd ON wd.ward_id = ci.ward_id
ORDER BY ct.name, ad.street;

-- 9.6 Смены врачей и записи: часы работы, пересечение смены с приёмом
SELECT format_fio(e.surname, e.first_name, e.patronymic) AS doctor, s.started_at::date AS day,
       to_char(s.started_at, 'HH24:MI') || '-' || to_char(s.ended_at, 'HH24:MI') AS shift,
       round(extract(epoch FROM s.ended_at - s.started_at) / 3600, 1) AS hours,
       count(a.appointment_id) FILTER (WHERE (s.started_at, s.ended_at) OVERLAPS (a.planned_at, upper(a.planned_period))) AS overlaps_cnt,
       count(a.appointment_id) FILTER (WHERE tstzrange(s.started_at, s.ended_at) @> a.planned_period) AS inside_cnt,
       min(lower(a.planned_period)) AS first_visit, max(upper(a.planned_period)) AS last_visit_end
FROM doctor_schedule s
JOIN work_assignment w ON w.work_id = s.work_id
JOIN employee e ON e.employee_id = w.employee_id
LEFT JOIN appointment a ON a.doctor_work_id = s.work_id AND a.planned_period && tstzrange(s.started_at, s.ended_at)
WHERE s.started_at >= DATE '2026-12-07' AND s.started_at < DATE '2026-12-12'
GROUP BY e.employee_id, e.surname, e.first_name, e.patronymic, s.schedule_id
ORDER BY day, doctor;

-- 9.7 Сертификаты врачей: дней до окончания и статус
SELECT format_fio(e.surname, e.first_name, e.patronymic) AS employee, sp.name, q.valid_until,
       q.valid_until - current_date AS days_left,
       CASE WHEN q.valid_until IS NULL THEN 'бессрочный'
            WHEN q.valid_until < current_date THEN 'истёк ' || to_char(q.valid_until, 'DD.MM.YYYY')
            WHEN q.valid_until <= current_date + 30 THEN 'истекает в течение 30 дней'
            ELSE 'действует' END AS state,
       to_char(age(q.valid_until, q.valid_from), 'YY "л." MM "мес."') AS period
FROM qualification q JOIN employee e USING (employee_id) JOIN specialty sp USING (specialty_id)
WHERE q.valid_until IS NOT NULL
ORDER BY q.valid_until;

-- 9.8 Карточка пациента в JSON (как её отдаёт сервер приложения)
SELECT json_build_object(
           'patient', format_fio(p.surname, p.first_name, p.patronymic),
           'card', c.card_number,
           'birth_date', p.birth_date,
           'allergies', (SELECT json_agg(al.name) FROM patient_allergy pa JOIN allergen al USING (allergen_id) WHERE pa.card_id = c.card_id),
           'visits', (SELECT json_agg(json_build_object('at', a.planned_at, 'status', a.status) ORDER BY a.planned_at)
                        FROM appointment a WHERE a.card_id = c.card_id)) AS card_json
FROM patient p JOIN medical_card c USING (patient_id)
WHERE p.oms_number = '7801100000000102';

-- Тема 10. Рекурсивные подзапросы

-- 10.1 Маршрут пациента по палатам за каждую госпитализацию с переводами: шаг и путь «401 -> 403 -> 402»
WITH RECURSIVE route AS (
    SELECT pl.hospitalization_id, pl.placement_id, pl.ended_at, 1 AS step, wd.number::text AS path
    FROM placement pl JOIN hospitalization h USING (hospitalization_id) JOIN ward wd USING (ward_id)
    WHERE pl.started_at = h.admitted_at
    UNION ALL
    SELECT nx.hospitalization_id, nx.placement_id, nx.ended_at, r.step + 1, r.path || ' -> ' || wd.number
    FROM route r
    JOIN placement nx ON nx.hospitalization_id = r.hospitalization_id AND nx.started_at = r.ended_at
    JOIN ward wd ON wd.ward_id = nx.ward_id
)
SELECT DISTINCT ON (r.hospitalization_id) format_fio(p.surname, p.first_name, p.patronymic) AS patient,
       r.step AS placements, r.path
FROM route r
JOIN hospitalization h USING (hospitalization_id) JOIN medical_card c USING (card_id) JOIN patient p USING (patient_id)
WHERE r.hospitalization_id IN (SELECT hospitalization_id FROM placement GROUP BY 1 HAVING count(*) > 1)
ORDER BY r.hospitalization_id, r.step DESC;

-- 10.2 Сетка 15-минутных слотов врача на 16.12.2026 по его смене и отметка занятых (без generate_series)
WITH RECURSIVE slots AS (
    SELECT s.work_id, s.started_at AS slot, s.ended_at
    FROM doctor_schedule s JOIN work_assignment w USING (work_id) JOIN employee e USING (employee_id)
    WHERE e.employee_no = 'EMP001' AND s.started_at::date = DATE '2026-12-16'
    UNION ALL
    SELECT work_id, slot + interval '15 minutes', ended_at FROM slots WHERE slot + interval '15 minutes' < ended_at
)
SELECT to_char(sl.slot, 'HH24:MI') AS slot,
       CASE WHEN a.appointment_id IS NULL THEN 'свободно'
            ELSE 'занято: ' || format_fio(p.surname, p.first_name, p.patronymic) END AS state
FROM slots sl
LEFT JOIN appointment a ON a.doctor_work_id = sl.work_id AND a.status NOT IN ('cancelled', 'no_show')
     AND a.planned_period && tstzrange(sl.slot, sl.slot + interval '15 minutes')
LEFT JOIN medical_card c ON c.card_id = a.card_id
LEFT JOIN patient p ON p.patient_id = c.patient_id
ORDER BY sl.slot;

-- 10.3 Календарь всех дней ноября с числом приёмов, включая дни без приёмов
WITH RECURSIVE days AS (
    SELECT DATE '2026-11-01' AS day
    UNION ALL
    SELECT day + 1 FROM days WHERE day < DATE '2026-11-30'
)
SELECT d.day, (ARRAY['пн','вт','ср','чт','пт','сб','вс'])[extract(isodow FROM d.day)::int] AS weekday,
       count(a.appointment_id) AS appointments,
       count(DISTINCT a.doctor_work_id) AS doctors
FROM days d
LEFT JOIN appointment a ON a.planned_at::date = d.day AND a.status <> 'cancelled'
GROUP BY d.day
ORDER BY d.day;

-- 10.4 Смена лечащих врачей в госпитализации пациента Андреева Б. Г. по цепочке
WITH RECURSIVE care AS (
    SELECT ap.hospitalization_id, ap.care_id, ap.doctor_work_id, ap.started_at, ap.ended_at, 1 AS n
    FROM attending_physician ap JOIN hospitalization h USING (hospitalization_id)
    WHERE ap.started_at = h.admitted_at
    UNION ALL
    SELECT nx.hospitalization_id, nx.care_id, nx.doctor_work_id, nx.started_at, nx.ended_at, c.n + 1
    FROM care c JOIN attending_physician nx ON nx.hospitalization_id = c.hospitalization_id AND nx.started_at = c.ended_at
)
SELECT format_fio(p.surname, p.first_name, p.patronymic) AS patient, c.n,
       format_fio(e.surname, e.first_name, e.patronymic) AS doctor, d.name AS department, c.started_at, c.ended_at
FROM care c
JOIN work_assignment w ON w.work_id = c.doctor_work_id JOIN employee e ON e.employee_id = w.employee_id
JOIN department d ON d.department_id = w.department_id
JOIN hospitalization h ON h.hospitalization_id = c.hospitalization_id
JOIN medical_card mc ON mc.card_id = h.card_id JOIN patient p ON p.patient_id = mc.patient_id
WHERE c.hospitalization_id IN (SELECT hospitalization_id FROM attending_physician GROUP BY 1 HAVING count(*) > 1)
ORDER BY c.hospitalization_id, c.n;

-- 10.5 План повторных визитов каждые 30 дней от последнего визита до конца марта 2027 для пациентов с гипертензией (I10, I11.9); показываются только будущие даты
WITH RECURSIVE base AS (
    SELECT c.card_id, max(a.actual_completed_at)::date AS last_visit
    FROM appointment a JOIN medical_card c USING (card_id)
    JOIN patient_diagnosis pd USING (appointment_id) JOIN diagnosis dg USING (diagnosis_id)
    WHERE dg.icd_code IN ('I10', 'I11.9') AND pd.confirmation = 'confirmed'
    GROUP BY c.card_id
), plan AS (
    SELECT card_id, last_visit + 30 AS visit_date, 1 AS visit_no FROM base
    UNION ALL
    SELECT card_id, visit_date + 30, visit_no + 1 FROM plan WHERE visit_date + 30 <= DATE '2027-03-31'
)
SELECT format_fio(p.surname, p.first_name, p.patronymic) AS patient, pl.visit_no, pl.visit_date,
       (ARRAY['пн','вт','ср','чт','пт','сб','вс'])[extract(isodow FROM pl.visit_date)::int] AS weekday
FROM plan pl JOIN medical_card c USING (card_id) JOIN patient p USING (patient_id)
WHERE pl.visit_date >= current_date
ORDER BY patient, pl.visit_no;

-- 10.6 Цепочка назначений в рамках одной госпитализации: каждое следующее оформлено после выполнения предыдущего
WITH RECURSIVE chain AS (
    SELECT o.hospitalization_id, o.order_id, o.ordered_at, e.completed_at, s.name::text AS path, 1 AS depth
    FROM medical_order o JOIN service s USING (service_id) LEFT JOIN order_execution e USING (order_id)
    WHERE o.hospitalization_id IS NOT NULL
      AND o.ordered_at = (SELECT min(o2.ordered_at) FROM medical_order o2 WHERE o2.hospitalization_id = o.hospitalization_id)
    UNION ALL
    SELECT nx.hospitalization_id, nx.order_id, nx.ordered_at, e.completed_at, ch.path || ' -> ' || s.name, ch.depth + 1
    FROM chain ch
    JOIN LATERAL (SELECT o.* FROM medical_order o WHERE o.hospitalization_id = ch.hospitalization_id
                  AND o.ordered_at > coalesce(ch.completed_at, ch.ordered_at) ORDER BY o.ordered_at LIMIT 1) nx ON true
    JOIN service s ON s.service_id = nx.service_id
    LEFT JOIN order_execution e ON e.order_id = nx.order_id
)
SELECT DISTINCT ON (hospitalization_id) hospitalization_id, depth, path
FROM chain ORDER BY hospitalization_id, depth DESC;

-- 10.7 История версий записи о выполнении назначения по журналу аудита: каждая следующая версия начинается с того состояния, на котором закончилась предыдущая (old_row = предыдущий new_row)
WITH RECURSIVE target AS (
    SELECT (new_row ->> 'execution_id')::bigint AS execution_id
    FROM audit_log WHERE table_name = 'order_execution' AND operation = 'UPDATE'
    ORDER BY happened_at DESC, audit_id DESC LIMIT 1
), versions AS (
    SELECT l.audit_id, l.happened_at, l.operation, l.new_row, 1 AS version
    FROM audit_log l JOIN target t ON (l.new_row ->> 'execution_id')::bigint = t.execution_id
    WHERE l.table_name = 'order_execution' AND l.operation = 'INSERT'
    UNION ALL
    SELECT l.audit_id, l.happened_at, l.operation, l.new_row, v.version + 1
    FROM versions v
    JOIN audit_log l ON l.table_name = 'order_execution' AND l.old_row = v.new_row AND l.audit_id > v.audit_id
)
SELECT version, happened_at, operation, new_row ->> 'execution_id' AS execution_id, new_row ->> 'status' AS status,
       new_row ->> 'started_at' AS started_at, new_row ->> 'completed_at' AS completed_at
FROM versions ORDER BY version;

-- Тема 11. Сводные (перекрёстные) таблицы

-- 11.1 Отделения × месяцы по числу завершённых приёмов, со строкой и столбцом «Итого»
SELECT coalesce(d.name, 'ИТОГО') AS department,
       count(*) FILTER (WHERE date_trunc('month', a.planned_at) = DATE '2026-09-01') AS sep,
       count(*) FILTER (WHERE date_trunc('month', a.planned_at) = DATE '2026-10-01') AS oct,
       count(*) FILTER (WHERE date_trunc('month', a.planned_at) = DATE '2026-11-01') AS nov,
       count(*) FILTER (WHERE date_trunc('month', a.planned_at) = DATE '2026-12-01') AS dec,
       count(*) AS total
FROM appointment a JOIN work_assignment w ON w.work_id = a.doctor_work_id JOIN department d USING (department_id)
WHERE a.status = 'completed'
GROUP BY ROLLUP (d.name)
ORDER BY GROUPING(d.name), d.name;

-- 11.2 Врачи × статусы приёма
SELECT format_fio(e.surname, e.first_name, e.patronymic) AS doctor,
       sum(CASE WHEN a.status = 'scheduled' THEN 1 ELSE 0 END) AS scheduled,
       sum(CASE WHEN a.status = 'in_progress' THEN 1 ELSE 0 END) AS in_progress,
       sum(CASE WHEN a.status = 'completed' THEN 1 ELSE 0 END) AS completed,
       sum(CASE WHEN a.status = 'cancelled' THEN 1 ELSE 0 END) AS cancelled,
       sum(CASE WHEN a.status = 'no_show' THEN 1 ELSE 0 END) AS no_show
FROM appointment a JOIN work_assignment w ON w.work_id = a.doctor_work_id JOIN employee e USING (employee_id)
GROUP BY e.employee_id
ORDER BY doctor;

-- 11.3 Отделения-исполнители × виды услуг
SELECT department, jsonb_object_agg(kind, cnt ORDER BY kind) AS executions_by_kind, sum(cnt) AS total
FROM (SELECT d.name AS department, s.kind, count(*) AS cnt
        FROM order_execution e JOIN department d USING (department_id)
        JOIN medical_order o USING (order_id) JOIN service s USING (service_id)
       GROUP BY d.name, s.kind) t
GROUP BY department
ORDER BY total DESC;

-- 11.4 Должности × медицинские действия (матрица разрешённых действий)
SELECT pos.name AS position,
       max(CASE WHEN pa.action_code = 'consultation' THEN '+' END) AS consultation,
       max(CASE WHEN pa.action_code = 'diagnose' THEN '+' END) AS diagnose,
       max(CASE WHEN pa.action_code = 'order' THEN '+' END) AS "order",
       max(CASE WHEN pa.action_code = 'attend' THEN '+' END) AS attend,
       max(CASE WHEN pa.action_code = 'study' THEN '+' END) AS study,
       max(CASE WHEN pa.action_code = 'procedure' THEN '+' END) AS procedure,
       max(CASE WHEN pa.action_code = 'operation' THEN '+' END) AS operation,
       max(CASE WHEN pa.action_code = 'assist' THEN '+' END) AS assist,
       max(CASE WHEN pa.action_code = 'report_result' THEN '+' END) AS report_result,
       max(CASE WHEN pa.action_code = 'manage_department' THEN '+' END) AS manage
FROM position pos LEFT JOIN position_action pa USING (position_id)
GROUP BY pos.position_id, pos.name
ORDER BY pos.position_id;

-- 11.5 Роли × разрешения (матрица доступа) с числом пользователей у роли
SELECT r.name AS role,
       (SELECT count(*) FROM account_role ar WHERE ar.role_id = r.role_id AND ar.revoked_at IS NULL) AS users,
       bool_or(pm.code = 'patient.read') AS patient_read, bool_or(pm.code = 'patient.write') AS patient_write,
       bool_or(pm.code = 'appointment.write') AS appointment_write, bool_or(pm.code = 'diagnosis.write') AS diagnosis_write,
       bool_or(pm.code = 'order.write') AS order_write, bool_or(pm.code = 'execution.write') AS execution_write,
       bool_or(pm.code = 'hospital.write') AS hospital_write, bool_or(pm.code = 'access.manage') AS access_manage,
       bool_or(pm.code = 'audit.read') AS audit_read, bool_or(pm.code = 'own.read') AS own_read
FROM role r JOIN role_permission rp USING (role_id) JOIN permission pm USING (permission_id)
GROUP BY r.role_id, r.name
ORDER BY r.role_id;

-- 11.6 Месяцы поступления × исходы госпитализаций
SELECT to_char(h.admitted_at, 'YYYY-MM') AS month,
       count(*) FILTER (WHERE h.outcome = 'recovered') AS recovered,
       count(*) FILTER (WHERE h.outcome = 'improved') AS improved,
       count(*) FILTER (WHERE h.outcome = 'unchanged') AS unchanged,
       count(*) FILTER (WHERE h.outcome = 'transferred') AS transferred,
       count(*) FILTER (WHERE h.outcome = 'left_against_advice') AS left_against_advice,
       count(*) FILTER (WHERE h.discharged_at IS NULL) AS still_in_hospital
FROM hospitalization h JOIN medical_card c USING (card_id)
GROUP BY 1 ORDER BY 1;

-- 11.7 Классы диагнозов × возрастные группы пациентов
SELECT left(dg.icd_code, 1) || ' - ' || CASE left(dg.icd_code, 1) WHEN 'I' THEN 'кровообращение' WHEN 'J' THEN 'дыхание'
           WHEN 'K' THEN 'пищеварение' WHEN 'E' THEN 'эндокринные' WHEN 'G' THEN 'нервная система'
           WHEN 'M' THEN 'опорно-двигательная' ELSE 'прочие' END AS icd_class,
       count(*) FILTER (WHERE patient_age(p.birth_date) < 18) AS "0-17",
       count(*) FILTER (WHERE patient_age(p.birth_date) BETWEEN 18 AND 44) AS "18-44",
       count(*) FILTER (WHERE patient_age(p.birth_date) BETWEEN 45 AND 64) AS "45-64",
       count(*) FILTER (WHERE patient_age(p.birth_date) >= 65) AS "65+"
FROM patient_diagnosis pd
JOIN diagnosis dg USING (diagnosis_id)
JOIN medical_card c ON c.card_id = context_card(pd.appointment_id, pd.hospitalization_id)
JOIN patient p USING (patient_id)
WHERE pd.voided_at IS NULL
GROUP BY 1 ORDER BY 1;

-- Тема 12. Оконные функции

-- 12.1 Рейтинг врачей по числу завершённых приёмов внутри отделения
SELECT d.name AS department, format_fio(e.surname, e.first_name, e.patronymic) AS doctor, count(*) AS completed,
       row_number() OVER (PARTITION BY d.name ORDER BY count(*) DESC) AS row_no,
       rank() OVER (PARTITION BY d.name ORDER BY count(*) DESC) AS rnk,
       dense_rank() OVER (ORDER BY count(*) DESC) AS overall_dense_rank
FROM appointment a JOIN work_assignment w ON w.work_id = a.doctor_work_id
JOIN employee e USING (employee_id) JOIN department d USING (department_id)
WHERE a.status = 'completed'
GROUP BY d.name, e.employee_id;

-- 12.2 Сколько дней прошло с предыдущего визита пациента и когда следующий
SELECT format_fio(p.surname, p.first_name, p.patronymic) AS patient, a.planned_at::date AS visit,
       lag(a.planned_at::date) OVER w AS previous_visit,
       a.planned_at::date - lag(a.planned_at::date) OVER w AS days_since_previous,
       lead(a.planned_at::date) OVER w AS next_visit
FROM appointment a JOIN medical_card c USING (card_id) JOIN patient p USING (patient_id)
WHERE a.status IN ('completed', 'scheduled')
WINDOW w AS (PARTITION BY a.card_id ORDER BY a.planned_at)
ORDER BY patient, visit;

-- 12.3 Накопительное число приёмов по дням и скользящее среднее за 7 дней
SELECT day, cnt,
       sum(cnt) OVER (ORDER BY day) AS running_total,
       round(avg(cnt) OVER (ORDER BY day ROWS BETWEEN 6 PRECEDING AND CURRENT ROW), 2) AS moving_avg_7
FROM (SELECT a.planned_at::date AS day, count(*) AS cnt
        FROM appointment a JOIN work_assignment w ON w.work_id = a.doctor_work_id
       WHERE a.status = 'completed' GROUP BY 1) AS daily
ORDER BY day;

-- 12.4 Первый и последний диагноз пациента, возрастная квартиль, процентиль врача по загрузке
SELECT DISTINCT format_fio(p.surname, p.first_name, p.patronymic) AS patient,
       first_value(dg.icd_code) OVER w AS first_diagnosis,
       last_value(dg.icd_code) OVER (w ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING) AS last_diagnosis,
       count(*) OVER (PARTITION BY c.card_id) AS diagnoses
FROM patient_diagnosis pd
JOIN diagnosis dg USING (diagnosis_id)
JOIN medical_card c ON c.card_id = context_card(pd.appointment_id, pd.hospitalization_id)
JOIN patient p USING (patient_id)
WINDOW w AS (PARTITION BY c.card_id ORDER BY pd.recorded_at)
ORDER BY patient;

SELECT format_fio(p.surname, p.first_name, p.patronymic) AS patient, patient_age(p.birth_date) AS age,
       ntile(4) OVER (ORDER BY p.birth_date DESC) AS age_quartile
FROM patient p JOIN medical_card c USING (patient_id)
ORDER BY age;

SELECT doctor, month, load_percent,
       round(percent_rank() OVER (PARTITION BY month ORDER BY load_percent)::numeric, 2) AS pct_rank,
       round(cume_dist() OVER (PARTITION BY month ORDER BY load_percent)::numeric, 2) AS cume
FROM v_doctor_workload
ORDER BY month, load_percent DESC;

-- 12.5 Длительность каждого размещения и его доля во всей госпитализации
SELECT pl.hospitalization_id, wd.number AS ward,
       round(extract(epoch FROM coalesce(pl.ended_at, now()) - pl.started_at) / 86400, 1) AS days,
       round(100 * extract(epoch FROM coalesce(pl.ended_at, now()) - pl.started_at)
             / sum(extract(epoch FROM coalesce(pl.ended_at, now()) - pl.started_at)) OVER (PARTITION BY pl.hospitalization_id), 1) AS share_percent
FROM placement pl JOIN ward wd USING (ward_id)
ORDER BY pl.hospitalization_id, pl.started_at;

-- 12.6 Отклонение фактической длительности приёма от средней у этого же врача
SELECT format_fio(e.surname, e.first_name, e.patronymic) AS doctor, a.planned_at,
       round(extract(epoch FROM a.actual_completed_at - a.actual_started_at) / 60) AS minutes,
       round(avg(extract(epoch FROM a.actual_completed_at - a.actual_started_at) / 60) OVER (PARTITION BY w.employee_id), 1) AS doctor_avg,
       round(extract(epoch FROM a.actual_completed_at - a.actual_started_at) / 60
             - avg(extract(epoch FROM a.actual_completed_at - a.actual_started_at) / 60) OVER (PARTITION BY w.employee_id), 1) AS deviation
FROM appointment a JOIN work_assignment w ON w.work_id = a.doctor_work_id JOIN employee e USING (employee_id)
WHERE a.status = 'completed' AND a.planned_at >= DATE '2026-12-01'
ORDER BY doctor, a.planned_at;

-- 12.7 Нумерация смен врача за декабрь и перерыв между соседними сменами
SELECT format_fio(e.surname, e.first_name, e.patronymic) AS doctor, s.started_at,
       row_number() OVER (PARTITION BY s.work_id ORDER BY s.started_at) AS shift_no,
       s.started_at - lag(s.ended_at) OVER (PARTITION BY s.work_id ORDER BY s.started_at) AS break_before
FROM doctor_schedule s JOIN work_assignment w USING (work_id) JOIN employee e USING (employee_id)
WHERE s.started_at >= DATE '2026-12-01'
ORDER BY doctor, s.started_at;

-- 12.8 Три самых частых услуги каждого вида
SELECT kind, name, orders, place
FROM (SELECT s.kind, s.name, count(*) AS orders,
             row_number() OVER (PARTITION BY s.kind ORDER BY count(*) DESC, s.name) AS place
        FROM medical_order o JOIN service s USING (service_id)
       GROUP BY s.kind, s.name) t
WHERE place <= 3
ORDER BY kind, place;

-- 12.9 Число приёмов врача за предыдущие 7 дней на каждую дату его приёма
SELECT doctor, day::date AS day, cnt,
       sum(cnt) OVER (PARTITION BY doctor ORDER BY day RANGE BETWEEN INTERVAL '7 days' PRECEDING AND CURRENT ROW) AS last_7_days
FROM (SELECT format_fio(e.surname, e.first_name, e.patronymic) AS doctor, a.planned_at::date::timestamp AS day, count(*) AS cnt
        FROM appointment a JOIN work_assignment w ON w.work_id = a.doctor_work_id JOIN employee e USING (employee_id)
       WHERE a.status = 'completed' AND a.planned_at >= DATE '2026-11-01'
       GROUP BY 1, 2) t
ORDER BY doctor, day;
