BEGIN;
SET LOCAL search_path = pg_catalog;
ALTER TABLE project.ward
    ADD CONSTRAINT ward_floor_range CHECK (floor BETWEEN -5 AND 100);
ALTER TABLE project.patient
    ADD CONSTRAINT patient_birth_date_range
    CHECK (birth_date >= DATE '1900-01-01'
       AND birth_date <= (created_at AT TIME ZONE 'Europe/Moscow')::date);
ALTER TABLE project.medical_card
    ADD CONSTRAINT medical_card_opened_on_range CHECK (opened_on >= DATE '1900-01-01');
ALTER TABLE project.patient_allergy
    ADD CONSTRAINT patient_allergy_identified_range CHECK (identified_on >= DATE '1900-01-01');
ALTER TABLE project.qualification
    ADD CONSTRAINT qualification_valid_from_range CHECK (valid_from >= DATE '1900-01-01');
COMMIT;
