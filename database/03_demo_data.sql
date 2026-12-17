BEGIN;
SET LOCAL TIME ZONE 'Europe/Moscow';

CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA public;

CREATE TEMP TABLE k (key text PRIMARY KEY, id bigint NOT NULL) ON COMMIT DROP;

DO $$
DECLARE
    v_border constant timestamptz := timestamptz '2026-12-14 14:00';
    v_hash constant text := public.crypt(current_setting('medklinik.demo_password'), public.gen_salt('bf', 10));
    v_city bigint; v_addr bigint; v_id bigint; v_org smallint;
    s record; h record; r double precision; v_slot timestamptz; v_minutes int;
    v_card bigint; v_app bigint; v_spec text; v_status text; v_shift int;
    v_start timestamptz; v_end timestamptz; v_ord bigint; v_exe bigint; v_svc text;
    v_hosp bigint; v_text text[]; v_opts text[]; v_i int;
BEGIN
    PERFORM 1 FROM project.integrity_lock WHERE singleton FOR UPDATE;
    IF EXISTS (SELECT FROM project.medical_card WHERE card_number LIKE 'MK-%') THEN
        RAISE NOTICE 'Тестовые данные уже загружены';
        RETURN;
    END IF;
    PERFORM setseed(0.2026);

    INSERT INTO project.country (country_code, name) VALUES ('RU', 'Россия') ON CONFLICT DO NOTHING;
    INSERT INTO project.city (country_code, region, name) VALUES
        ('RU', 'г. Санкт-Петербург', 'Санкт-Петербург'),
        ('RU', 'Ленинградская область', 'Всеволожск'),
        ('RU', 'Ленинградская область', 'Гатчина');
    INSERT INTO k SELECT 'city_' || n, city_id FROM project.city
        JOIN (VALUES ('Санкт-Петербург','spb'), ('Всеволожск','vsev'), ('Гатчина','gat')) v(nm, n) ON v.nm = city.name;

    WITH a(key, city, street, house, bld, apt) AS (VALUES
        ('a_main','spb','Лиговский проспект','125',NULL,NULL),
        ('a_poly','spb','улица Марата','40',NULL,NULL),
        ('a_diag','spb','Лиговский проспект','127','2',NULL),
        ('a01','spb','Невский проспект','88',NULL,'14'), ('a02','spb','улица Рубинштейна','23',NULL,'7'),
        ('a03','spb','Московский проспект','171',NULL,'102'), ('a04','spb','улица Бассейная','41','1','55'),
        ('a05','spb','проспект Ветеранов','110',NULL,'230'), ('a06','spb','улица Садовая','32',NULL,'9'),
        ('a07','spb','Гражданский проспект','84','2','17'), ('a08','spb','проспект Просвещения','33',NULL,'301'),
        ('a09','spb','улица Савушкина','126',NULL,'48'), ('a10','spb','Лиговский проспект','50',NULL,'12'),
        ('a11','spb','улица Звёздная','8',NULL,'76'), ('a12','spb','проспект Энгельса','154',NULL,'211'),
        ('a13','spb','Комендантский проспект','17','1','90'), ('a14','spb','улица Типанова','27',NULL,'34'),
        ('a15','spb','Каменноостровский проспект','42',NULL,'5'), ('a16','spb','улица Коллонтай','21',NULL,'150'),
        ('a17','vsev','Октябрьский проспект','92',NULL,'18'), ('a18','vsev','улица Плоткина','3',NULL,'44'),
        ('a19','gat','проспект 25 Октября','28',NULL,'61'), ('a20','gat','улица Чехова','5',NULL,NULL),
        ('a21','spb','улица Ленсовета','69',NULL,'27'), ('a22','spb','Дунайский проспект','31','1','112'),
        ('a23','spb','улица Пулковская','10',NULL,'83'), ('a24','spb','проспект Стачек','99',NULL,'15'))
    , ins AS (
        INSERT INTO project.address (city_id, street, house, building, apartment)
        SELECT (SELECT id FROM k WHERE key = 'city_' || a.city), street, house, bld, apt FROM a
        RETURNING address_id, city_id, street, house, building, apartment)
    INSERT INTO k SELECT a.key, ins.address_id FROM a JOIN ins ON ins.street = a.street AND ins.house = a.house
        AND ins.building IS NOT DISTINCT FROM a.bld AND ins.apartment IS NOT DISTINCT FROM a.apt;

    IF NOT EXISTS (SELECT FROM project.organization) THEN
        INSERT INTO project.organization (name, address_id, phone, email)
        VALUES ('СПб ГБУЗ «Городская многопрофильная больница № 12»', (SELECT id FROM k WHERE key = 'a_main'),
                '+7 (812) 555-12-00', 'info@gmb12.example.ru');
    END IF;
    SELECT organization_id INTO v_org FROM project.organization LIMIT 1;

    WITH b(key, addr, nm) AS (VALUES ('b_main','a_main','Главный корпус'),
        ('b_poly','a_poly','Корпус поликлиники'), ('b_diag','a_diag','Диагностический корпус'))
    , ins AS (INSERT INTO project.building (organization_id, address_id, name)
        SELECT v_org, (SELECT id FROM k WHERE key = b.addr), nm FROM b RETURNING building_id, name)
    INSERT INTO k SELECT b.key, ins.building_id FROM b JOIN ins ON ins.name = b.nm;

    WITH d(key, bld, nm, kind) AS (VALUES
        ('d_poly','b_poly','Терапевтическое отделение поликлиники','outpatient'),
        ('d_kdo','b_poly','Консультативно-диагностическое отделение','outpatient'),
        ('d_adm','b_main','Приёмное отделение','admission'),
        ('d_ther','b_main','Терапевтическое отделение','inpatient'),
        ('d_card','b_main','Кардиологическое отделение','inpatient'),
        ('d_surg','b_main','Хирургическое отделение','inpatient'),
        ('d_rad','b_diag','Отделение лучевой диагностики','diagnostic'),
        ('d_lab','b_diag','Клинико-диагностическая лаборатория','diagnostic'),
        ('d_admin','b_main','Администрация','administrative'),
        ('d_supp','b_main','Хозяйственная служба','support'))
    , ins AS (INSERT INTO project.department (building_id, name, kind)
        SELECT (SELECT id FROM k WHERE key = d.bld), nm, kind FROM d RETURNING department_id, name)
    INSERT INTO k SELECT d.key, ins.department_id FROM d JOIN ins ON ins.name = d.nm;

    WITH w(key, dep, num, fl, purpose) AS (VALUES
        ('w201','d_ther','201',2,'Общая палата'), ('w202','d_ther','202',2,'Общая палата'),
        ('w203','d_ther','203',2,'Общая палата'), ('w204','d_ther','204',2,'Палата повышенной комфортности'),
        ('w205','d_ther','205',2,'Изолятор'),
        ('w301','d_card','301',3,'Общая палата'), ('w302','d_card','302',3,'Общая палата'),
        ('w303','d_card','303',3,'Палата интенсивной терапии'),
        ('w401','d_surg','401',4,'Общая палата'), ('w402','d_surg','402',4,'Общая палата'),
        ('w403','d_surg','403',4,'Послеоперационная палата'), ('w404','d_surg','404',5,'Общая палата'))
    , ins AS (INSERT INTO project.ward (department_id, number, floor, purpose)
        SELECT (SELECT id FROM k WHERE key = w.dep), num, fl, purpose FROM w RETURNING ward_id, department_id, number)
    INSERT INTO k SELECT w.key, ins.ward_id FROM w JOIN ins ON ins.number = w.num AND ins.department_id = (SELECT id FROM k WHERE key = w.dep);

    CREATE TEMP TABLE sp (key text, nm text) ON COMMIT DROP;
    INSERT INTO sp VALUES ('s_ther','Терапия'), ('s_card','Кардиология'), ('s_neur','Неврология'),
        ('s_surg','Хирургия'), ('s_rad','Рентгенология'), ('s_us','Ультразвуковая диагностика'),
        ('s_lab','Клиническая лабораторная диагностика'), ('s_nurse','Сестринское дело'),
        ('s_gp','Общая врачебная практика');
    INSERT INTO project.specialty (name) SELECT nm FROM sp ON CONFLICT (name) DO NOTHING;
    INSERT INTO k SELECT sp.key, spc.specialty_id FROM sp JOIN project.specialty spc ON spc.name = sp.nm;

    WITH e(key, no, sur, fst, pat, ph) AS (VALUES
        ('e01','EMP001','Иванова','Анна','Сергеевна','+7 911 201-11-01'),
        ('e02','EMP002','Петров','Илья','Владимирович','+7 911 201-11-02'),
        ('e03','EMP003','Кузнецова','Мария','Олеговна','+7 911 201-11-03'),
        ('e04','EMP004','Волков','Сергей','Николаевич','+7 911 201-11-04'),
        ('e05','EMP005','Белова','Ольга','Андреевна','+7 911 201-11-05'),
        ('e06','EMP006','Орлов','Денис','Игоревич','+7 911 201-11-06'),
        ('e07','EMP007','Смирнов','Андрей','Петрович','+7 911 201-11-07'),
        ('e08','EMP008','Фёдорова','Татьяна','Юрьевна','+7 911 201-11-08'),
        ('e09','EMP009','Морозова','Ирина','Викторовна','+7 911 201-11-09'),
        ('e10','EMP010','Соколов','Алексей','Михайлович','+7 911 201-11-10'),
        ('e11','EMP011','Лебедев','Павел','Сергеевич','+7 911 201-11-11'),
        ('e12','EMP012','Смирнова','Елена','Викторовна','+7 911 201-11-12'),
        ('e13','EMP013','Козлов','Дмитрий','Андреевич','+7 911 201-11-13'),
        ('e14','EMP014','Новикова','Светлана','Павловна','+7 911 201-11-14'),
        ('e15','EMP015','Егорова','Юлия','Александровна',NULL),
        ('e16','EMP016','Захаров','Николай','Ильич',NULL),
        ('e17','EMP017','Павлова','Наталья','Геннадьевна','+7 911 201-11-17'),
        ('e18','EMP018','Григорьева','Ксения','Романовна','+7 911 201-11-18'),
        ('e19','EMP019','Тарасова','Людмила','Ивановна',NULL),
        ('e20','EMP020','Николаева','Вера','Степановна','+7 911 201-11-20'),
        ('e21','EMP021','Алексеев','Роман','Олегович','+7 911 201-11-21'),
        ('e22','EMP022','Широков','Максим','Евгеньевич','+7 911 201-11-22'),
        ('e23','EMP023','Гусев','Виктор','Павлович',NULL),
        ('e24','EMP024','Ковалёва','Дарья','Андреевна','+7 911 201-11-24'))
    , ins AS (INSERT INTO project.employee (employee_no, surname, first_name, patronymic, phone)
        SELECT no, sur, fst, pat, ph FROM e RETURNING employee_id, employee_no)
    INSERT INTO k SELECT e.key, ins.employee_id FROM e JOIN ins ON ins.employee_no = e.no;

    INSERT INTO project.qualification (employee_id, specialty_id, category, certificate_number, valid_from, valid_until)
    SELECT (SELECT id FROM k WHERE key = q.e), (SELECT id FROM k WHERE key = q.s), q.cat, q.cert, q.vf::date, q.vu::date
    FROM (VALUES
        ('e01','s_ther','highest','СЕРТ-2022-0101','2022-03-01',NULL),
        ('e01','s_gp','second','СЕРТ-2016-0102','2016-05-01','2021-04-30'),
        ('e02','s_ther','first','СЕРТ-2023-0201','2023-01-15','2027-01-14'),
        ('e03','s_ther','none','СЕРТ-2025-0301','2025-02-01',NULL),
        ('e04','s_card','highest','СЕРТ-2021-0401','2021-09-01','2026-12-31'),
        ('e05','s_neur','first','СЕРТ-2022-0501','2022-06-01',NULL),
        ('e06','s_surg','first','СЕРТ-2020-0601','2020-10-01',NULL),
        ('e07','s_ther','highest','СЕРТ-2019-0701','2019-01-01',NULL),
        ('e08','s_ther','second','СЕРТ-2024-0801','2024-02-01',NULL),
        ('e09','s_card','highest','СЕРТ-2018-0901','2018-04-01',NULL),
        ('e10','s_surg','highest','СЕРТ-2017-1001','2017-09-01',NULL),
        ('e11','s_surg','first','СЕРТ-2023-1101','2023-03-01','2028-02-28'),
        ('e12','s_rad','first','СЕРТ-2021-1201','2021-01-01',NULL),
        ('e13','s_us','second','СЕРТ-2022-1301','2022-11-01','2027-01-20'),
        ('e14','s_lab','highest','СЕРТ-2019-1401','2019-06-01',NULL),
        ('e15','s_lab','none','СЕРТ-2024-1501','2024-01-01',NULL),
        ('e17','s_nurse','first','СЕРТ-2021-1701','2021-01-01',NULL),
        ('e18','s_nurse','second','СЕРТ-2022-1801','2022-01-01',NULL),
        ('e19','s_nurse','highest','СЕРТ-2020-1901','2020-01-01','2026-12-20'),
        ('e24','s_ther','first','СЕРТ-2020-2401','2020-01-01',NULL)) q(e, s, cat, cert, vf, vu);

    WITH w(key, e, dep, pos, sp, st, en, fr) AS (VALUES
        ('w01','e01','d_poly','DOCTOR','s_ther','2022-03-01',NULL,1.0),
        ('w02','e02','d_poly','DOCTOR','s_ther','2023-01-16',NULL,1.0),
        ('w03','e03','d_poly','DOCTOR','s_ther','2025-02-01',NULL,0.5),
        ('w04','e04','d_kdo','DOCTOR','s_card','2021-09-01',NULL,0.5),
        ('w05','e04','d_card','DOCTOR','s_card','2021-09-01',NULL,1.0),
        ('w06','e05','d_kdo','DOCTOR','s_neur','2022-06-01',NULL,1.0),
        ('w07','e06','d_kdo','SURGEON','s_surg','2020-10-01',NULL,0.5),
        ('w08','e06','d_surg','SURGEON','s_surg','2020-10-01',NULL,1.0),
        ('w09','e07','d_ther','HEAD_DOCTOR','s_ther','2019-01-01',NULL,1.0),
        ('w10','e08','d_ther','DOCTOR','s_ther','2024-02-01',NULL,1.0),
        ('w11','e09','d_card','HEAD_DOCTOR','s_card','2018-04-01',NULL,1.0),
        ('w12','e10','d_surg','HEAD_DOCTOR','s_surg','2017-09-01',NULL,1.0),
        ('w13','e11','d_surg','SURGEON','s_surg','2023-03-01',NULL,1.0),
        ('w14','e12','d_rad','DIAGNOSTIC_DOCTOR','s_rad','2021-01-01',NULL,1.0),
        ('w15','e13','d_rad','DIAGNOSTIC_DOCTOR','s_us','2022-11-01',NULL,1.0),
        ('w16','e14','d_lab','DIAGNOSTIC_DOCTOR','s_lab','2019-06-01',NULL,1.0),
        ('w17','e15','d_lab','LAB_TECHNICIAN',NULL,'2024-01-01',NULL,1.0),
        ('w18','e16','d_lab','LAB_TECHNICIAN',NULL,'2020-05-01','2026-06-30',1.0),
        ('w19','e17','d_ther','NURSE',NULL,'2021-01-01',NULL,1.0),
        ('w20','e18','d_surg','NURSE',NULL,'2022-01-01',NULL,1.0),
        ('w21','e19','d_card','NURSE',NULL,'2020-01-01',NULL,1.25),
        ('w22','e20','d_poly','REGISTRAR',NULL,'2023-01-01',NULL,1.0),
        ('w23','e21','d_adm','REGISTRAR',NULL,'2024-01-01',NULL,1.0),
        ('w24','e22','d_admin','REGISTRAR',NULL,'2020-01-01',NULL,1.0),
        ('w25','e23','d_supp','SUPPORT',NULL,'2019-01-01',NULL,0.75),
        ('w26','e24','d_poly','DOCTOR','s_ther','2020-01-01','2026-03-31',1.0))
    , src AS (SELECT w.*, (SELECT id FROM k WHERE key = w.e) AS emp_id, (SELECT id FROM k WHERE key = w.dep) AS dep_id,
                (SELECT position_id FROM project.position WHERE code = w.pos) AS pos_id FROM w)
    , ins AS (INSERT INTO project.work_assignment (employee_id, department_id, position_id, specialty_id, started_at, ended_at, employment_fraction)
        SELECT emp_id, dep_id, pos_id, (SELECT id FROM k WHERE key = src.sp), st::timestamptz, en::timestamptz, fr FROM src
        RETURNING work_id, employee_id, department_id, position_id)
    INSERT INTO k SELECT src.key, ins.work_id FROM src JOIN ins ON ins.employee_id = src.emp_id WHERE ins.department_id = src.dep_id AND ins.position_id = src.pos_id;

    INSERT INTO project.department_head (department_id, work_id, started_at)
    SELECT (SELECT id FROM k WHERE key = dh.d), (SELECT id FROM k WHERE key = dh.w), dh.st::timestamptz
    FROM (VALUES ('d_ther','w09','2019-01-01'), ('d_card','w11','2018-04-01'), ('d_surg','w12','2017-09-01')) dh(d, w, st);

    INSERT INTO project.doctor_schedule (work_id, started_at, ended_at)
    SELECT (SELECT id FROM k WHERE key = t.w), g.day::date + t.t1, g.day::date + t.t2
    FROM generate_series(date '2026-09-01', date '2026-12-26', interval '1 day') AS g(day)
    JOIN (VALUES
        ('w01', 1, time '08:00', time '14:00'), ('w01', 3, time '08:00', time '14:00'), ('w01', 5, time '08:00', time '14:00'),
        ('w01', 2, time '14:00', time '20:00'), ('w01', 4, time '14:00', time '20:00'),
        ('w02', 2, time '08:00', time '14:00'), ('w02', 4, time '08:00', time '14:00'),
        ('w02', 1, time '14:00', time '20:00'), ('w02', 3, time '14:00', time '20:00'), ('w02', 5, time '14:00', time '20:00'),
        ('w03', 2, time '09:00', time '13:00'), ('w03', 4, time '09:00', time '13:00'),
        ('w04', 1, time '14:00', time '18:00'), ('w04', 3, time '14:00', time '18:00'),
        ('w06', 1, time '09:00', time '15:00'), ('w06', 2, time '09:00', time '15:00'), ('w06', 3, time '09:00', time '15:00'),
        ('w06', 4, time '09:00', time '15:00'), ('w06', 5, time '09:00', time '15:00'),
        ('w07', 2, time '15:00', time '19:00'), ('w07', 5, time '15:00', time '19:00')) t(w, dow, t1, t2)
      ON extract(isodow FROM g.day) = t.dow;

    WITH p(key, sur, fst, pat, bd, sex, oms, ph, em, addr, opened) AS (VALUES
        ('p01','Морозов','Александр','Сергеевич','2006-07-19','male','7801100000000101','+7 921 300-01-01','a.morozov@mail.example','a01','2018-09-03'),
        ('p02','Соколова','Наталья','Игоревна','1989-04-12','female','7801100000000102','+7 921 300-01-02','n.sokolova@mail.example','a02','2012-02-15'),
        ('p03','Иванов','Пётр','Алексеевич','1956-11-30','male','7801100000000103','+7 921 300-01-03',NULL,'a03','2010-05-20'),
        ('p04','Ивашкина','Елена','Дмитриевна','1978-03-08','female','7801100000000104','+7 921 300-01-04','ivashkina@mail.example','a04','2015-10-01'),
        ('p05','Кравцова','Ирина','Павловна','1965-09-14','female','7801100000000105','+7 921 300-01-05',NULL,'a05','2011-03-11'),
        ('p06','Попов','Виктор','Иванович','1949-01-25','male','7801100000000106',NULL,NULL,'a06','2010-01-12'),
        ('p07','Васильева','Ольга','Николаевна','1992-06-02','female','7801100000000107','+7 921 300-01-07','olga.vas@mail.example','a07','2019-08-22'),
        ('p08','Михайлов','Николай','Петрович','1952-12-17','male','7801100000000108','+7 921 300-01-08',NULL,'a08','2010-11-04'),
        ('p09','Новиков','Артём','Владимирович','2001-02-28','male','7801100000000109','+7 921 300-01-09','artem.n@mail.example','a09','2020-01-15'),
        ('p10','Фёдоров','Глеб','Станиславович','1985-08-09','male','7801100000000110','+7 921 300-01-10','g.fedorov@mail.example','a10','2016-06-30'),
        ('p11','Ковалёва','Людмила','Анатольевна','1960-04-03','female','7801100000000111','+7 921 300-01-11',NULL,'a11','2010-09-09'),
        ('p12','Иванченко','Сергей','Олегович','1974-10-21','male','7801100000000112','+7 921 300-01-12','s.ivanchenko@mail.example','a12','2014-04-18'),
        ('p13','Лебедева','Анастасия','Романовна','1998-12-05','female','7801100000000113','+7 921 300-01-13','nastya.l@mail.example','a13','2017-02-01'),
        ('p14','Семёнова','Галина','Фёдоровна','1958-07-27','female','7801100000000114',NULL,NULL,'a14','2010-03-03'),
        ('p15','Егоров','Константин','Ильич','1969-05-16','male','7801100000000115','+7 921 300-01-15',NULL,'a15','2013-07-07'),
        ('p16','Павлов','Михаил','Андреевич','2010-09-01','male','7801100000000116',NULL,NULL,'a16','2010-09-20'),
        ('p17','Козлова','Дарья','Сергеевна','1995-01-19','female','7801100000000117','+7 921 300-01-17','dasha.kozlova@mail.example','a17','2018-01-10'),
        ('p18','Степанов','Олег','Викторович','1981-11-11','male','7801100000000118','+7 921 300-01-18',NULL,'a18','2015-05-05'),
        ('p19','Николаева','Татьяна','Борисовна','1971-02-14','female','7801100000000119','+7 921 300-01-19','t.nikolaeva@mail.example','a19','2012-12-12'),
        ('p20','Орлова','Вероника','Алексеевна','2003-04-30','female','7801100000000120','+7 921 300-01-20','veronika.o@mail.example','a20','2021-09-01'),
        ('p21','Андреев','Борис','Геннадьевич','1947-08-06','male','7801100000000121','+7 921 300-01-21',NULL,'a21','2010-02-02'),
        ('p22','Макаров','Денис','Юрьевич','1987-03-23','male','7801100000000122','+7 921 300-01-22','d.makarov@mail.example','a22','2016-11-11'),
        ('p23','Зайцева','Светлана','Олеговна','1963-06-18','female','7801100000000123',NULL,NULL,'a23','2011-08-08'),
        ('p24','Соловьёв','Игорь','Николаевич','1976-12-29','male','7801100000000124','+7 921 300-01-24',NULL,'a24','2014-01-20'),
        ('p25','Борисова','Елизавета','Максимовна','2012-05-07','female','7801100000000125',NULL,NULL,'a01','2012-05-20'),
        ('p26','Яковлева','Марина','Валерьевна','1968-10-10','female','7801100000000126','+7 921 300-01-26','m.yakovleva@mail.example','a03','2012-06-06'),
        ('p27','Григорьев','Станислав','Петрович','1990-07-04','male','7801100000000127','+7 921 300-01-27',NULL,'a05','2018-03-15'),
        ('p28','Романова','Алина','Игоревна','1999-09-21','female','7801100000000128','+7 921 300-01-28','alina.r@mail.example','a07','2019-10-10'),
        ('p29','Воробьёв','Евгений','Сергеевич','1955-03-01','male','7801100000000129','+7 921 300-01-29',NULL,'a09','2010-06-15'),
        ('p30','Сергеева','Нина','Васильевна','1951-01-13','female','7801100000000130',NULL,NULL,'a11','2010-04-04'),
        ('p31','Кузьмин','Аркадий','Львович','1983-05-25','male','7801100000000131','+7 921 300-01-31','a.kuzmin@mail.example','a13','2017-07-17'),
        ('p32','Белова','Кристина','Андреевна','1994-08-15','female','7801100000000132','+7 921 300-01-32','kristina.b@mail.example','a15','2019-02-02'),
        ('p33','Тихонов','Валерий','Михайлович','1966-02-08','male','7801100000000133','+7 921 300-01-33',NULL,'a17','2013-11-30'),
        ('p34','Ершова','Полина','Дмитриевна','2000-11-27','female','7801100000000134','+7 921 300-01-34','polina.e@mail.example','a19','2020-12-01'),
        ('p35','Комаров','Фёдор','Алексеевич','1972-04-19','male','7801100000000135','+7 921 300-01-35',NULL,'a21','2014-09-09'),
        ('p36','Ильина','Валентина','Петровна','1945-12-24','female','7801100000000136',NULL,NULL,'a23','2010-01-25'),
        ('p37','Гусева','Оксана','Юрьевна','1980-06-06','female','7801100000000137','+7 921 300-01-37','oksana.g@mail.example','a02','2015-03-03'),
        ('p38','Титов','Роман','Евгеньевич','1997-10-03','male','7801100000000138','+7 921 300-01-38','r.titov@mail.example','a04','2018-08-08'),
        ('p39','Кудрявцева','Жанна','Олеговна','1962-01-31','female','7801100000000139','+7 921 300-01-39',NULL,'a06','2011-11-11'),
        ('p40','Баранов','Леонид','Игоревич','1950-09-09','male','7801100000000140','+7 921 300-01-40',NULL,'a08','2010-10-10'),
        ('p41','Ефимова','Ангелина','Сергеевна','2008-03-15','female','7801100000000141',NULL,NULL,'a10','2008-04-01'),
        ('p42','Иванова','Софья','Михайловна','1993-07-22','female','7801100000000142','+7 921 300-01-42','sofia.iv@mail.example','a12','2019-05-05'),
        ('p43','Королёв','Даниил','Антонович','1988-02-02','male','7801100000000143','+7 921 300-01-43','d.korolev@mail.example','a14','2026-11-20'),
        ('p44','Широкова','Алла','Викторовна','1979-05-05','female','7801100000000144',NULL,NULL,'a16','2026-12-01'),
        ('p45','Медведев','Юрий','Борисович','1961-12-12','male','7801100000000145','+7 921 300-01-45',NULL,NULL,'2026-12-10'))
    , ins AS (INSERT INTO project.patient (surname, first_name, patronymic, birth_date, sex, oms_number, phone, email, address_id, created_at)
        SELECT sur, fst, pat, bd::date, sex, oms, ph, em, (SELECT id FROM k WHERE key = p.addr), opened::date + time '09:00' FROM p
        RETURNING patient_id, oms_number)
    INSERT INTO k SELECT p.key, ins.patient_id FROM p JOIN ins ON ins.oms_number = p.oms;

    WITH p(key, opened, bg, rh) AS (
        SELECT k.key, p.created_at::date,
               (ARRAY['O','A','B','AB'])[1 + (row_number() OVER (ORDER BY k.key)) % 4],
               CASE WHEN (row_number() OVER (ORDER BY k.key)) % 7 = 0 THEN 'negative' ELSE 'positive' END
        FROM k JOIN project.patient p ON p.patient_id = k.id WHERE k.key ~ '^p[0-9]{2}$')
    , ins AS (INSERT INTO project.medical_card (card_number, patient_id, opened_on, blood_group, rh)
        SELECT 'MK-' || extract(year FROM opened) || '-' || lpad(substr(p.key, 2), 6, '0'),
               (SELECT id FROM k WHERE key = p.key), opened,
               CASE WHEN p.key IN ('p43','p44','p45','p16') THEN NULL ELSE bg END,
               CASE WHEN p.key IN ('p43','p44','p45','p16') THEN NULL ELSE rh END
        FROM p RETURNING card_id, patient_id)
    INSERT INTO k SELECT 'c' || substr(k.key, 2), ins.card_id FROM ins JOIN k ON k.id = ins.patient_id AND k.key ~ '^p[0-9]{2}$';

    INSERT INTO project.diagnosis (icd_code, name) VALUES
        ('I10', 'Эссенциальная (первичная) гипертензия'),
        ('I11.9', 'Гипертензивная болезнь с преимущественным поражением сердца без сердечной недостаточности'),
        ('I20.0', 'Нестабильная стенокардия'),
        ('I25.1', 'Атеросклеротическая болезнь сердца'),
        ('I48.9', 'Фибрилляция и трепетание предсердий неуточнённые'),
        ('I50.0', 'Застойная сердечная недостаточность'),
        ('J06.9', 'Острая инфекция верхних дыхательных путей неуточнённая'),
        ('J18.9', 'Пневмония неуточнённая'),
        ('J44.1', 'Хроническая обструктивная лёгочная болезнь с обострением'),
        ('J45.0', 'Астма с преобладанием аллергического компонента'),
        ('K29.7', 'Гастрит неуточнённый'),
        ('K35.8', 'Острый аппендицит, другой и неуточнённый'),
        ('K40.9', 'Односторонняя паховая грыжа без непроходимости или гангрены'),
        ('K46.0', 'Грыжа брюшной полости с непроходимостью без гангрены'),
        ('K80.2', 'Камни желчного пузыря без холецистита'),
        ('E11.9', 'Сахарный диабет 2 типа без осложнений'),
        ('E11.6', 'Сахарный диабет 2 типа с другими уточнёнными осложнениями'),
        ('M54.5', 'Боль внизу спины'),
        ('G43.0', 'Мигрень без ауры'),
        ('G44.2', 'Головная боль напряжённого типа'),
        ('N10', 'Острый тубулоинтерстициальный нефрит'),
        ('T81.4', 'Инфекция, связанная с процедурой')
    ON CONFLICT (icd_code) DO NOTHING;
    INSERT INTO k SELECT 'icd_' || icd_code, diagnosis_id FROM project.diagnosis;

    INSERT INTO project.allergen (name) VALUES ('Пенициллин'), ('Йод'), ('Лидокаин'), ('Латекс'),
        ('Ацетилсалициловая кислота'), ('Цитрусовые'), ('Пыльца берёзы') ON CONFLICT (name) DO NOTHING;
    INSERT INTO k SELECT 'al_' || allergen_id, allergen_id FROM project.allergen;

    INSERT INTO project.service (code, name, kind) VALUES
        ('B01.015.001', 'Консультация врача-кардиолога', 'consultation'),
        ('B01.023.001', 'Консультация врача-невролога', 'consultation'),
        ('A06.09.007', 'Рентгенография органов грудной клетки', 'study'),
        ('A06.03.016', 'Рентгенография поясничного отдела позвоночника', 'study'),
        ('A04.16.001', 'УЗИ органов брюшной полости', 'study'),
        ('A04.10.002', 'Эхокардиография', 'study'),
        ('A05.10.006', 'Электрокардиография', 'study'),
        ('B03.016.003', 'Общий анализ крови', 'study'),
        ('B03.016.004', 'Биохимический анализ крови', 'study'),
        ('A09.05.023', 'Определение глюкозы в крови', 'study'),
        ('A11.12.003', 'Внутривенная инфузия', 'procedure'),
        ('A15.01.001', 'Перевязка послеоперационной раны', 'procedure'),
        ('A16.18.009', 'Аппендэктомия', 'operation'),
        ('A16.14.009', 'Лапароскопическая холецистэктомия', 'operation'),
        ('A16.30.001', 'Грыжесечение', 'operation')
    ON CONFLICT DO NOTHING;
    INSERT INTO k SELECT 'svc_' || code, service_id FROM project.service;

    FOR s IN
        SELECT ds.schedule_id, ds.work_id, ds.started_at, ds.ended_at, kw.key AS wkey
        FROM project.doctor_schedule ds JOIN k kw ON kw.id = ds.work_id AND kw.key IN ('w01','w02','w03','w04','w06','w07')
        WHERE ds.started_at >= timestamptz '2026-09-01'
        ORDER BY ds.started_at, ds.work_id
    LOOP
        v_spec := CASE s.wkey WHEN 'w04' THEN 'card' WHEN 'w06' THEN 'neur' WHEN 'w07' THEN 'surg' ELSE 'ther' END;
        v_minutes := CASE v_spec WHEN 'ther' THEN (ARRAY[20,30])[1 + floor(random() * 2)::int] WHEN 'surg' THEN 20 ELSE 30 END;
        v_slot := s.started_at;
        WHILE v_slot + make_interval(mins => v_minutes) <= s.ended_at LOOP
            r := random();
            IF r < (CASE WHEN v_slot < v_border THEN 0.22 ELSE 0.18 END) THEN
                SELECT c.id INTO v_card
                FROM k c JOIN project.medical_card mc ON mc.card_id = c.id
                WHERE c.key ~ '^c[0-9]{2}$' AND c.key NOT IN ('c43','c44','c45')
                  AND mc.opened_on <= v_slot::date
                  AND NOT EXISTS (SELECT FROM project.appointment a WHERE a.card_id = c.id
                                  AND a.planned_at::date = v_slot::date)
                ORDER BY random() LIMIT 1;
                IF v_card IS NOT NULL THEN
                    r := random();
                    v_status := CASE
                        WHEN v_slot >= v_border THEN CASE WHEN r < 0.08 THEN 'cancelled' ELSE 'scheduled' END
                        WHEN r < 0.07 THEN 'cancelled' WHEN r < 0.14 THEN 'no_show' ELSE 'completed' END;
                    v_shift := floor(random() * 6)::int;
                    v_start := v_slot + make_interval(mins => v_shift);
                    v_end := v_slot + make_interval(mins => v_minutes - 1);
                    v_opts := CASE v_spec
                        WHEN 'ther' THEN (ARRAY[
                            ARRAY['Кашель, температура 37,8','Острая инфекция дыхательных путей, лечение амбулаторно','J06.9'],
                            ARRAY['Головная боль, повышение давления до 160/95','Артериальная гипертензия, коррекция терапии','I10'],
                            ARRAY['Боль в эпигастрии после еды','Гастрит, назначена диета и обследование','K29.7'],
                            ARRAY['Жажда, сухость во рту','Контроль сахарного диабета, коррекция дозы','E11.9'],
                            ARRAY['Кашель с мокротой, одышка','Подозрение на пневмонию, направлен на рентгенографию','J18.9'],
                            ARRAY['Плановый осмотр, жалоб нет','Состояние удовлетворительное','I10']])
                        WHEN 'card' THEN (ARRAY[
                            ARRAY['Давящая боль за грудиной при нагрузке','Стенокардия напряжения, назначено обследование','I25.1'],
                            ARRAY['Перебои в работе сердца','Нарушение ритма, назначен контроль ЭКГ','I48.9'],
                            ARRAY['Одышка, отёки ног к вечеру','Сердечная недостаточность, коррекция терапии','I50.0'],
                            ARRAY['Повышение давления до 170/100','Гипертензивная болезнь сердца','I11.9']])
                        WHEN 'neur' THEN (ARRAY[
                            ARRAY['Приступообразная головная боль','Мигрень без ауры, подобрана терапия','G43.0'],
                            ARRAY['Давящая головная боль к вечеру','Головная боль напряжения','G44.2'],
                            ARRAY['Боль в пояснице после подъёма тяжести','Люмбалгия, назначена рентгенография','M54.5']])
                        ELSE (ARRAY[
                            ARRAY['Тяжесть в правом подреберье','Желчнокаменная болезнь, рекомендована плановая операция','K80.2'],
                            ARRAY['Выпячивание в паховой области','Паховая грыжа, рекомендована плановая операция','K40.9'],
                            ARRAY['Контроль после операции','Послеоперационный период без осложнений','K80.2']])
                    END;
                    v_i := 1 + floor(random() * array_length(v_opts, 1))::int;
                    v_text := ARRAY[v_opts[v_i][1], v_opts[v_i][2], v_opts[v_i][3]];
                    INSERT INTO project.appointment (card_id, doctor_work_id, planned_at, duration_minutes, status,
                        actual_started_at, actual_completed_at, complaints, examination, recommendations, result, cancellation_reason, created_at)
                    VALUES (v_card, s.work_id, v_slot, v_minutes, v_status,
                        CASE WHEN v_status = 'completed' THEN v_start END,
                        CASE WHEN v_status = 'completed' THEN v_end END,
                        CASE WHEN v_status IN ('completed','scheduled') THEN v_text[1] END,
                        CASE WHEN v_status = 'completed' THEN 'Общее состояние удовлетворительное, АД и пульс измерены' END,
                        CASE WHEN v_status = 'completed' THEN 'Повторный приём по показаниям' END,
                        CASE WHEN v_status = 'completed' THEN v_text[2] END,
                        CASE WHEN v_status = 'cancelled' THEN (ARRAY['Пациент отменил запись по телефону',
                            'Болезнь врача, запись перенесена','Пациент записался к другому специалисту'])[1 + floor(random() * 3)::int] END,
                        least(v_slot - interval '3 days', v_border - interval '1 day'))
                    RETURNING appointment_id INTO v_app;

                    IF v_status = 'completed' THEN
                        r := random();
                        IF r < 0.8 THEN
                            INSERT INTO project.patient_diagnosis (appointment_id, diagnosis_id, author_work_id, recorded_at, kind, confirmation, note)
                            VALUES (v_app, (SELECT id FROM k WHERE key = 'icd_' || v_text[3]), s.work_id, v_start + interval '5 minutes', 'primary',
                                    CASE WHEN random() < 0.62 THEN 'confirmed' WHEN random() < 0.9 THEN 'suspected' ELSE 'excluded' END, NULL);
                            IF random() < 0.15 THEN
                                v_svc := (ARRAY['I10','E11.9','K29.7','M54.5'])[1 + floor(random() * 4)::int];
                                INSERT INTO project.patient_diagnosis (appointment_id, diagnosis_id, author_work_id, recorded_at, kind, confirmation)
                                VALUES (v_app, (SELECT id FROM k WHERE key = 'icd_' || v_svc),
                                        s.work_id, v_start + interval '7 minutes', 'concomitant', 'confirmed');
                            END IF;
                        END IF;
                        IF random() < 0.35 THEN
                            v_svc := CASE v_spec
                                WHEN 'ther' THEN (ARRAY['B03.016.003','B03.016.004','A06.09.007','A05.10.006','A09.05.023'])[1 + floor(random() * 5)::int]
                                WHEN 'card' THEN (ARRAY['A05.10.006','A04.10.002','B03.016.004'])[1 + floor(random() * 3)::int]
                                WHEN 'neur' THEN (ARRAY['A06.03.016','B03.016.003'])[1 + floor(random() * 2)::int]
                                ELSE 'A04.16.001' END;
                            IF v_spec = 'ther' AND random() < 0.12 THEN v_svc := 'B01.015.001'; END IF;
                            INSERT INTO project.medical_order (appointment_id, author_work_id, service_id, ordered_at, instructions)
                            VALUES (v_app, s.work_id, (SELECT id FROM k WHERE key = 'svc_' || v_svc), v_start + interval '8 minutes',
                                    CASE WHEN v_svc LIKE 'B03%' OR v_svc LIKE 'A09%' THEN 'Натощак, в утренние часы' END)
                            RETURNING order_id INTO v_ord;
                            INSERT INTO k VALUES ('ord_' || v_ord, v_ord);
                        END IF;
                    END IF;
                END IF;
            END IF;
            v_slot := v_slot + interval '1 hour';
        END LOOP;
    END LOOP;

    FOR h IN
        SELECT o.order_id, o.ordered_at, sv.code, sv.kind
        FROM project.medical_order o JOIN project.service sv USING (service_id)
        WHERE o.appointment_id IS NOT NULL ORDER BY o.order_id
    LOOP
        r := random();
        v_start := (h.ordered_at::date + 1 + floor(random() * 3)::int) + time '09:00' + make_interval(mins => floor(random() * 240)::int);
        IF v_start > v_border - interval '2 hours' OR r < 0.08 THEN
            CONTINUE;
        ELSIF r < 0.13 THEN
            UPDATE project.medical_order SET cancelled_at = h.ordered_at + interval '1 day',
                cancellation_reason = 'Пациент отказался от исследования' WHERE order_id = h.order_id;
            CONTINUE;
        END IF;
        INSERT INTO project.order_execution (order_id, department_id, started_at)
        VALUES (h.order_id, (SELECT id FROM k WHERE key = CASE
                    WHEN h.kind = 'consultation' THEN 'd_kdo'
                    WHEN h.code LIKE 'B03%' OR h.code LIKE 'A09%' THEN 'd_lab' ELSE 'd_rad' END), v_start)
        RETURNING execution_id INTO v_exe;
        IF h.kind = 'consultation' THEN
            INSERT INTO project.execution_participant VALUES (v_exe, (SELECT id FROM k WHERE key = 'w04'), 'performer');
            v_text := ARRAY['Осмотр кардиолога', 'Рекомендована коррекция антигипертензивной терапии'];
        ELSIF h.code LIKE 'B03%' OR h.code LIKE 'A09%' THEN
            INSERT INTO project.execution_participant VALUES (v_exe, (SELECT id FROM k WHERE key = 'w17'), 'performer'),
                                                             (v_exe, (SELECT id FROM k WHERE key = 'w16'), 'reporter');
            INSERT INTO project.study (execution_id, specimen, method, conclusion)
            VALUES (v_exe, 'Венозная кровь', 'Автоматический анализатор',
                    (ARRAY['Показатели в пределах нормы','Умеренный лейкоцитоз','Повышение глюкозы до 7,8 ммоль/л',
                           'Повышение холестерина до 6,4 ммоль/л'])[1 + floor(random() * 4)::int]);
            v_text := ARRAY['Анализ выполнен', NULL];
        ELSE
            INSERT INTO project.execution_participant VALUES (v_exe, (SELECT id FROM k WHERE key =
                CASE WHEN h.code IN ('A04.16.001','A04.10.002','A05.10.006') THEN 'w15' ELSE 'w14' END), 'performer'),
                (v_exe, (SELECT id FROM k WHERE key = CASE WHEN h.code IN ('A04.16.001','A04.10.002','A05.10.006') THEN 'w15' ELSE 'w14' END), 'reporter');
            INSERT INTO project.study (execution_id, method, conclusion)
            VALUES (v_exe, CASE WHEN h.code LIKE 'A06%' THEN 'Рентгенография' WHEN h.code LIKE 'A04%' THEN 'Ультразвуковое исследование'
                               ELSE 'Электрокардиография в 12 отведениях' END,
                    (ARRAY['Патологических изменений не выявлено','Признаки хронического воспаления',
                           'Очаговые изменения, рекомендована консультация','Без отрицательной динамики'])[1 + floor(random() * 4)::int]);
            v_text := ARRAY['Исследование выполнено, заключение сохранено', NULL];
        END IF;
        IF random() < 0.04 THEN
            UPDATE project.order_execution SET status = 'cancelled', completed_at = v_start + interval '10 minutes',
                cancellation_reason = 'Пациент не явился на исследование' WHERE execution_id = v_exe;
        ELSE
            UPDATE project.order_execution SET status = 'completed', completed_at = v_start + interval '35 minutes',
                result = coalesce(v_text[2], v_text[1]) WHERE execution_id = v_exe;
        END IF;
    END LOOP;

    INSERT INTO project.patient_allergy (card_id, allergen_id, reaction, identified_on, recorded_at, author_work_id)
    SELECT (SELECT id FROM k WHERE key = a.c), (SELECT allergen_id FROM project.allergen WHERE name = a.al), a.reaction,
           a.idn::date, a.rec::timestamptz, (SELECT id FROM k WHERE key = a.w)
    FROM (VALUES
        ('c02','Пенициллин','Крапивница','2015-04-10','2026-09-08 10:15','w01'),
        ('c03','Йод','Отёк Квинке','2019-02-01','2026-09-09 15:20','w02'),
        ('c05','Ацетилсалициловая кислота','Бронхоспазм','2020-06-15','2026-09-15 11:00','w01'),
        ('c07','Пыльца берёзы','Ринит, конъюнктивит','2012-05-01','2026-09-22 09:40','w06'),
        ('c08','Пенициллин','Сыпь','2001-03-03','2026-10-05 14:30','w04'),
        ('c13','Цитрусовые','Крапивница','2010-01-01','2026-10-12 10:10','w01'),
        ('c17','Латекс','Контактный дерматит','2021-07-07','2026-09-21 16:00','w07'),
        ('c21','Лидокаин','Падение давления','2018-11-20','2026-09-29 15:30','w02'),
        ('c26','Йод','Зуд, покраснение кожи','2016-08-08','2026-10-06 11:45','w06'),
        ('c30','Пенициллин','Анафилактический шок','1995-05-05','2026-10-19 10:30','w01'),
        ('c35','Латекс','Крапивница','2022-02-22','2026-11-03 09:20','w06'),
        ('c40','Ацетилсалициловая кислота','Бронхоспазм','2017-12-01','2026-11-25 12:00','w02')) a(c, al, reaction, idn, rec, w);

    FOR h IN
        SELECT * FROM (VALUES
            (1,'c05','w201','2026-09-03 10:00','Внебольничная пневмония','w10',NULL,NULL,NULL,NULL,NULL,NULL,'2026-09-14 11:00','recovered','J18.9'),
            (2,'c11','w301','2026-09-10 14:30','Гипертонический криз','w05',NULL,NULL,NULL,NULL,NULL,NULL,'2026-09-19 12:00','improved','I11.9'),
            (3,'c17','w401','2026-09-22 22:15','Острый аппендицит','w08','w403','2026-09-23 02:00',NULL,'w402','2026-09-25 10:00',NULL,'2026-09-30 11:00','recovered','K35.8'),
            (4,'c02','w302','2026-09-25 09:00','Пароксизм фибрилляции предсердий','w05',NULL,NULL,NULL,NULL,NULL,NULL,'2026-10-01 15:00','transferred','I48.9'),
            (5,'c21','w202','2026-10-02 09:00','Обострение ХОБЛ','w09','w302','2026-10-06 13:00','w11',NULL,NULL,NULL,'2026-10-16 12:00','improved','J44.1'),
            (6,'c03','w303','2026-10-11 03:20','Нестабильная стенокардия','w11','w301','2026-10-13 10:00',NULL,NULL,NULL,NULL,'2026-10-24 11:30','improved','I20.0'),
            (7,'c26','w402','2026-10-19 08:00','Желчнокаменная болезнь, плановая холецистэктомия','w13',NULL,NULL,NULL,NULL,NULL,NULL,'2026-10-27 10:00','recovered','K80.2'),
            (8,'c30','w203','2026-11-02 12:00','Декомпенсация сахарного диабета 2 типа','w10',NULL,NULL,NULL,NULL,NULL,NULL,'2026-11-13 11:00','improved','E11.6'),
            (9,'c08','w302','2026-11-08 16:00','Фибрилляция предсердий','w05',NULL,NULL,NULL,NULL,NULL,NULL,'2026-11-15 12:00','unchanged','I48.9'),
            (10,'c35','w401','2026-11-16 20:00','Ущемлённая грыжа','w08','w403','2026-11-17 00:30',NULL,NULL,NULL,NULL,'2026-11-24 10:00','recovered','K46.0'),
            (11,'c14','w201','2026-11-20 09:30','Острый пиелонефрит','w10',NULL,NULL,NULL,NULL,NULL,NULL,'2026-11-28 18:00','left_against_advice','N10'),
            (12,'c08','w301','2026-12-01 10:00','Хроническая сердечная недостаточность, декомпенсация','w11','w303','2026-12-03 07:30',NULL,NULL,NULL,NULL,NULL,NULL,'I50.0'),
            (13,'c40','w204','2026-12-05 11:00','Пневмония','w09',NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL,'J18.9'),
            (14,'c22','w402','2026-12-08 09:00','Плановая операция по поводу паховой грыжи','w13','w403','2026-12-09 12:30',NULL,NULL,NULL,NULL,NULL,NULL,'K40.9'))
            t(n, c, ward, adm, reason, doc, tw1, tt1, td1, tw2, tt2, td2, dis, outcome, icd)
        ORDER BY n
    LOOP
        v_hosp := project.admit_patient((SELECT id FROM k WHERE key = h.c), (SELECT id FROM k WHERE key = h.ward),
                                        h.adm::timestamptz, h.reason, (SELECT id FROM k WHERE key = h.doc));
        INSERT INTO k VALUES ('h' || lpad(h.n::text, 2, '0'), v_hosp);
        INSERT INTO project.patient_diagnosis (hospitalization_id, diagnosis_id, author_work_id, recorded_at, kind, confirmation)
        VALUES (v_hosp, (SELECT id FROM k WHERE key = 'icd_' || h.icd), (SELECT id FROM k WHERE key = h.doc),
                h.adm::timestamptz + interval '1 hour', 'primary', 'confirmed');
        IF h.tw1 IS NOT NULL THEN
            PERFORM project.transfer_patient(v_hosp, (SELECT id FROM k WHERE key = h.tw1), h.tt1::timestamptz, (SELECT id FROM k WHERE key = h.td1));
        END IF;
        IF h.tw2 IS NOT NULL THEN
            PERFORM project.transfer_patient(v_hosp, (SELECT id FROM k WHERE key = h.tw2), h.tt2::timestamptz, (SELECT id FROM k WHERE key = h.td2));
        END IF;
        IF h.dis IS NOT NULL THEN
            PERFORM project.discharge_patient(v_hosp, h.dis::timestamptz, h.outcome,
                CASE h.outcome WHEN 'transferred' THEN 'Переведён в региональный сосудистый центр'
                               WHEN 'left_against_advice' THEN 'Покинул стационар по собственному желанию, предупреждён о рисках'
                               ELSE 'Наблюдение участкового терапевта, контрольный приём через 2 недели' END);
        END IF;
    END LOOP;

    FOR h IN
        SELECT * FROM (VALUES
            ('h01','w10','B03.016.003','2026-09-03 11:30','d_lab','2026-09-04 08:30','study'),
            ('h01','w10','A06.09.007','2026-09-03 11:35','d_rad','2026-09-03 14:00','study'),
            ('h01','w10','A11.12.003','2026-09-03 11:40','d_ther','2026-09-03 13:00','procedure'),
            ('h01','w10','A06.09.007','2026-09-12 10:00','d_rad','2026-09-13 10:00','study'),
            ('h02','w05','A05.10.006','2026-09-10 15:00','d_rad','2026-09-10 15:30','study'),
            ('h02','w05','B03.016.004','2026-09-10 15:05','d_lab','2026-09-11 08:30','study'),
            ('h03','w08','A04.16.001','2026-09-22 22:30','d_rad','2026-09-22 22:40','study'),
            ('h03','w08','A16.18.009','2026-09-22 22:45','d_surg','2026-09-22 23:30','operation'),
            ('h03','w08','A15.01.001','2026-09-23 09:00','d_surg','2026-09-23 10:00','procedure'),
            ('h03','w08','A15.01.001','2026-09-26 09:00','d_surg','2026-09-26 10:00','procedure'),
            ('h04','w05','A05.10.006','2026-09-25 09:30','d_rad','2026-09-25 10:00','study'),
            ('h05','w09','A06.09.007','2026-10-02 10:00','d_rad','2026-10-02 12:00','study'),
            ('h05','w09','B01.015.001','2026-10-05 11:00','d_kdo','2026-10-05 15:00','consultation'),
            ('h05','w11','A04.10.002','2026-10-07 09:00','d_rad','2026-10-08 11:00','study'),
            ('h06','w11','A05.10.006','2026-10-11 03:40','d_rad','2026-10-11 04:00','study'),
            ('h06','w11','B03.016.004','2026-10-11 03:45','d_lab','2026-10-11 08:30','study'),
            ('h06','w11','A11.12.003','2026-10-11 04:00','d_card','2026-10-11 04:20','procedure'),
            ('h07','w13','A04.16.001','2026-10-19 09:00','d_rad','2026-10-19 11:00','study'),
            ('h07','w13','A16.14.009','2026-10-19 12:00','d_surg','2026-10-20 10:00','operation'),
            ('h07','w13','A15.01.001','2026-10-21 09:00','d_surg','2026-10-21 10:00','procedure'),
            ('h08','w10','A09.05.023','2026-11-02 13:00','d_lab','2026-11-03 08:00','study'),
            ('h08','w10','A09.05.023','2026-11-06 09:00','d_lab','2026-11-07 08:00','study'),
            ('h08','w10','A11.12.003','2026-11-02 13:10','d_ther','2026-11-02 14:00','procedure'),
            ('h09','w05','A05.10.006','2026-11-08 16:30','d_rad','2026-11-08 17:00','study'),
            ('h10','w08','A16.30.001','2026-11-16 20:30','d_surg','2026-11-16 21:30','operation'),
            ('h10','w08','A15.01.001','2026-11-18 09:00','d_surg','2026-11-18 10:00','procedure'),
            ('h11','w10','B03.016.003','2026-11-20 10:00','d_lab','2026-11-21 08:30','study'),
            ('h11','w10','A04.16.001','2026-11-20 10:05','d_rad','2026-11-20 14:00','study'),
            ('h12','w11','A04.10.002','2026-12-01 11:00','d_rad','2026-12-02 10:00','study'),
            ('h12','w11','A11.12.003','2026-12-01 11:10','d_card','2026-12-01 12:00','procedure'),
            ('h12','w11','B03.016.004','2026-12-13 09:00','d_lab','2026-12-14 08:30','study'),
            ('h13','w09','A06.09.007','2026-12-05 12:00','d_rad','2026-12-05 15:00','study'),
            ('h13','w09','B03.016.003','2026-12-05 12:05','d_lab','2026-12-06 08:30','study'),
            ('h13','w09','A11.12.003','2026-12-05 12:10','d_ther','2026-12-05 13:00','procedure'),
            ('h13','w09','A06.09.007','2026-12-12 10:00',NULL,NULL,'study'),
            ('h14','w13','A16.30.001','2026-12-08 10:00','d_surg','2026-12-09 10:00','operation'),
            ('h14','w13','A15.01.001','2026-12-10 09:00','d_surg','2026-12-10 10:00','procedure'),
            ('h14','w13','A15.01.001','2026-12-14 09:00','d_surg','2026-12-14 10:00','procedure'))
            t(hk, author, svc, ordered, dep, started, kind)
    LOOP
        INSERT INTO project.medical_order (hospitalization_id, author_work_id, service_id, ordered_at)
        VALUES ((SELECT id FROM k WHERE key = h.hk), (SELECT id FROM k WHERE key = h.author),
                (SELECT id FROM k WHERE key = 'svc_' || h.svc), h.ordered::timestamptz)
        RETURNING order_id INTO v_ord;
        CONTINUE WHEN h.dep IS NULL;
        v_start := h.started::timestamptz;
        INSERT INTO project.order_execution (order_id, department_id, started_at)
        VALUES (v_ord, (SELECT id FROM k WHERE key = h.dep), v_start) RETURNING execution_id INTO v_exe;
        CASE h.kind
        WHEN 'operation' THEN
            INSERT INTO project.execution_participant VALUES
                (v_exe, (SELECT id FROM k WHERE key = h.author), 'performer'),
                (v_exe, (SELECT id FROM k WHERE key = CASE WHEN h.author = 'w08' THEN 'w13' ELSE 'w08' END), 'assistant'),
                (v_exe, (SELECT id FROM k WHERE key = 'w20'), 'assistant');
            INSERT INTO project.operation_detail (execution_id, protocol, anesthesia, complications)
            VALUES (v_exe, 'Операция выполнена в плановом объёме, гемостаз, послойное ушивание раны',
                    CASE WHEN h.svc = 'A16.30.001' AND h.hk = 'h14' THEN 'Спинальная анестезия' ELSE 'Эндотрахеальный наркоз' END,
                    CASE WHEN h.hk = 'h10' THEN 'Серома послеоперационной раны' END);
            v_end := v_start + interval '80 minutes';
        WHEN 'procedure' THEN
            INSERT INTO project.execution_participant VALUES (v_exe, (SELECT id FROM k WHERE key =
                CASE h.dep WHEN 'd_ther' THEN 'w19' WHEN 'd_card' THEN 'w21' ELSE 'w20' END), 'performer');
            INSERT INTO project.procedure_detail (execution_id, technique, body_site)
            VALUES (v_exe, CASE WHEN h.svc = 'A11.12.003' THEN 'Капельное введение через периферический катетер' ELSE 'Асептическая перевязка' END,
                    CASE WHEN h.svc = 'A11.12.003' THEN 'Локтевая вена' ELSE 'Передняя брюшная стенка' END);
            v_end := v_start + interval '30 minutes';
        WHEN 'consultation' THEN
            INSERT INTO project.execution_participant VALUES (v_exe, (SELECT id FROM k WHERE key = 'w04'), 'performer');
            v_end := v_start + interval '30 minutes';
        ELSE
            IF h.dep = 'd_lab' THEN
                INSERT INTO project.execution_participant VALUES (v_exe, (SELECT id FROM k WHERE key = 'w17'), 'performer'),
                                                                 (v_exe, (SELECT id FROM k WHERE key = 'w16'), 'reporter');
                INSERT INTO project.study (execution_id, specimen, method, conclusion)
                VALUES (v_exe, 'Венозная кровь', 'Автоматический анализатор',
                        CASE WHEN h.started::date = date '2026-12-14' THEN NULL ELSE 'Отклонения от нормы, динамика положительная' END);
            ELSE
                INSERT INTO project.execution_participant VALUES
                    (v_exe, (SELECT id FROM k WHERE key = CASE WHEN h.svc LIKE 'A06%' THEN 'w14' ELSE 'w15' END), 'performer'),
                    (v_exe, (SELECT id FROM k WHERE key = CASE WHEN h.svc LIKE 'A06%' THEN 'w14' ELSE 'w15' END), 'reporter');
                INSERT INTO project.study (execution_id, method, conclusion)
                VALUES (v_exe, CASE WHEN h.svc LIKE 'A06%' THEN 'Рентгенография' WHEN h.svc LIKE 'A04%' THEN 'Ультразвуковое исследование'
                                    ELSE 'Электрокардиография в 12 отведениях' END,
                        CASE WHEN h.hk IN ('h01','h13') AND h.svc LIKE 'A06%' THEN 'Инфильтрация в нижней доле правого лёгкого'
                             ELSE 'Изменения соответствуют основному диагнозу' END);
            END IF;
            v_end := v_start + interval '40 minutes';
        END CASE;
        IF h.started::date < date '2026-12-14' THEN
            UPDATE project.order_execution SET status = 'completed', completed_at = v_end,
                result = 'Выполнено, результат внесён' WHERE execution_id = v_exe;
        END IF;
    END LOOP;

    INSERT INTO project.patient_diagnosis (hospitalization_id, diagnosis_id, author_work_id, recorded_at, kind, confirmation, note)
    VALUES ((SELECT id FROM k WHERE key = 'h10'), (SELECT id FROM k WHERE key = 'icd_T81.4'), (SELECT id FROM k WHERE key = 'w08'),
            timestamptz '2026-11-19 10:00', 'complication', 'suspected', 'Серома послеоперационной раны');
    INSERT INTO project.patient_diagnosis (hospitalization_id, diagnosis_id, author_work_id, recorded_at, kind, confirmation, voided_at, void_reason)
    VALUES ((SELECT id FROM k WHERE key = 'h05'), (SELECT id FROM k WHERE key = 'icd_J18.9'), (SELECT id FROM k WHERE key = 'w09'),
            timestamptz '2026-10-02 12:00', 'concomitant', 'suspected', timestamptz '2026-10-03 09:00', 'Не подтверждено рентгенографией');
    INSERT INTO project.patient_diagnosis (hospitalization_id, diagnosis_id, author_work_id, recorded_at, kind, confirmation)
    VALUES ((SELECT id FROM k WHERE key = 'h05'), (SELECT id FROM k WHERE key = 'icd_I25.1'), (SELECT id FROM k WHERE key = 'w11'),
            timestamptz '2026-10-06 14:00', 'concomitant', 'confirmed');

    WITH a(key, emp, pat, login, status, created) AS (VALUES
        ('acc_e01','e01',NULL,'ivanova_a','active','2026-09-01 09:00'),
        ('acc_e02','e02',NULL,'petrov_i','active','2026-09-01 09:05'),
        ('acc_e04','e04',NULL,'volkov_s','active','2026-09-01 09:10'),
        ('acc_e07','e07',NULL,'smirnov_a','active','2026-09-01 09:15'),
        ('acc_e11','e11',NULL,'lebedev_p','active','2026-09-01 09:20'),
        ('acc_e14','e14',NULL,'novikova_s','active','2026-09-01 09:25'),
        ('acc_e15','e15',NULL,'egorova_yu','active','2026-09-01 09:30'),
        ('acc_e17','e17',NULL,'pavlova_n','active','2026-09-01 09:35'),
        ('acc_e20','e20',NULL,'nikolaeva_v','active','2026-09-01 09:40'),
        ('acc_e21','e21',NULL,'alekseev_r','active','2026-09-01 09:45'),
        ('acc_e22','e22',NULL,'shirokov_m','active','2026-09-01 08:00'),
        ('acc_e24','e24',NULL,'kovaleva_d','closed','2026-09-01 09:50'),
        ('acc_p01',NULL,'p01','morozov_a','active','2026-09-05 12:00'),
        ('acc_p02',NULL,'p02','sokolova_n','active','2026-09-06 18:30'),
        ('acc_p04',NULL,'p04','ivashkina_e','active','2026-09-10 20:15'),
        ('acc_p07',NULL,'p07','vasileva_o','active','2026-09-12 08:45'),
        ('acc_p09',NULL,'p09','novikov_a','active','2026-09-20 21:00'),
        ('acc_p10',NULL,'p10','fedorov_g','blocked','2026-09-25 10:10'),
        ('acc_p13',NULL,'p13','lebedeva_a','active','2026-10-01 19:00'),
        ('acc_p20',NULL,'p20','orlova_v','active','2026-10-15 22:40'),
        ('acc_p28',NULL,'p28','romanova_a','active','2026-11-02 07:55'),
        ('acc_p42',NULL,'p42','ivanova_s','active','2026-11-20 13:30'))
    , ins AS (INSERT INTO project.account (employee_id, patient_id, login, password_hash, status, created_at)
        SELECT (SELECT id FROM k WHERE key = a.emp), (SELECT id FROM k WHERE key = a.pat), login, v_hash, status, created::timestamptz
        FROM a RETURNING account_id, login)
    INSERT INTO k SELECT a.key, ins.account_id FROM a JOIN ins USING (login);

    INSERT INTO project.account_role (account_id, role_id, granted_at, granted_by_employee_id, revoked_at, revoked_by_employee_id)
    SELECT (SELECT id FROM k WHERE key = g.acc), (SELECT role_id FROM project.role WHERE code = g.role),
           g.granted::timestamptz, (SELECT id FROM k WHERE key = g.by), g.revoked::timestamptz, (SELECT id FROM k WHERE key = g.rby)
    FROM (VALUES
        ('acc_e22','ADMIN','2026-09-01 08:00','e22',NULL,NULL),
        ('acc_e01','DOCTOR','2026-09-01 09:00','e22',NULL,NULL),
        ('acc_e02','DOCTOR','2026-09-01 09:05','e22',NULL,NULL),
        ('acc_e04','DOCTOR','2026-09-01 09:10','e22',NULL,NULL),
        ('acc_e07','DOCTOR','2026-09-01 09:15','e22',NULL,NULL),
        ('acc_e11','DOCTOR','2026-09-01 09:20','e22',NULL,NULL),
        ('acc_e14','LAB','2026-09-01 09:25','e22',NULL,NULL),
        ('acc_e14','DOCTOR','2026-09-01 09:26','e22',NULL,NULL),
        ('acc_e15','LAB','2026-09-01 09:30','e22',NULL,NULL),
        ('acc_e17','NURSE','2026-09-01 09:35','e22',NULL,NULL),
        ('acc_e20','REGISTRAR','2026-09-01 09:40','e22',NULL,NULL),
        ('acc_e20','ADMIN','2026-09-01 09:41','e22','2026-09-02 10:00','e22'),
        ('acc_e21','REGISTRAR','2026-09-01 09:45','e22',NULL,NULL),
        ('acc_e24','DOCTOR','2026-09-01 09:50','e22','2026-09-01 18:00','e22'),
        ('acc_p01','PATIENT','2026-09-05 12:00','e20',NULL,NULL),
        ('acc_p02','PATIENT','2026-09-06 18:30','e20',NULL,NULL),
        ('acc_p04','PATIENT','2026-09-10 20:15','e20',NULL,NULL),
        ('acc_p07','PATIENT','2026-09-12 08:45','e20',NULL,NULL),
        ('acc_p09','PATIENT','2026-09-20 21:00','e20',NULL,NULL),
        ('acc_p10','PATIENT','2026-09-25 10:10','e20','2026-11-30 12:00','e22'),
        ('acc_p13','PATIENT','2026-10-01 19:00','e20',NULL,NULL),
        ('acc_p20','PATIENT','2026-10-15 22:40','e20',NULL,NULL),
        ('acc_p28','PATIENT','2026-11-02 07:55','e20',NULL,NULL),
        ('acc_p42','PATIENT','2026-11-20 13:30','e20',NULL,NULL)) g(acc, role, granted, by, revoked, rby);
END;
$$;

COMMIT;
