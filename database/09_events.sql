BEGIN;

CREATE OR REPLACE FUNCTION project.notify_appointment_event() RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    PERFORM pg_notify('clinic_events', json_build_object(
        'event', CASE WHEN TG_OP = 'INSERT' THEN 'appointment_created'
                      WHEN NEW.status IS DISTINCT FROM OLD.status THEN 'appointment_' || NEW.status
                      ELSE 'appointment_changed' END,
        'appointment_id', NEW.appointment_id,
        'card_id', NEW.card_id,
        'doctor_work_id', NEW.doctor_work_id,
        'planned_at', NEW.planned_at,
        'at', clock_timestamp())::text);
    RETURN NULL;
END;
$$;

CREATE OR REPLACE TRIGGER trg_notify_appointment_event
AFTER INSERT OR UPDATE OF status, planned_at, doctor_work_id ON project.appointment
FOR EACH ROW EXECUTE FUNCTION project.notify_appointment_event();

COMMIT;

DO $$
BEGIN
    IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = current_user AND rolsuper) THEN
        RAISE NOTICE 'Event trigger пропущены: нужен суперпользователь';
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
