BEGIN;
ALTER TABLE project.ward            DROP CONSTRAINT IF EXISTS ward_floor_range;
ALTER TABLE project.patient         DROP CONSTRAINT IF EXISTS patient_birth_date_range;
ALTER TABLE project.medical_card    DROP CONSTRAINT IF EXISTS medical_card_opened_on_range;
ALTER TABLE project.patient_allergy DROP CONSTRAINT IF EXISTS patient_allergy_identified_range;
ALTER TABLE project.qualification   DROP CONSTRAINT IF EXISTS qualification_valid_from_range;
COMMIT;
