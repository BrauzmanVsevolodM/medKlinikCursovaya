package ru.course.medklinik.data.repository;

import java.time.LocalDate;
import java.util.List;
import ru.course.medklinik.data.remote.ClinicApi;
import ru.course.medklinik.model.Account;
import ru.course.medklinik.model.Appointment;
import ru.course.medklinik.model.Doctor;
import ru.course.medklinik.model.Slot;
import static ru.course.medklinik.model.Json.*;

public class AppointmentRepository extends Repository {
    public AppointmentRepository(ClinicApi api) {
        super(api);
    }
    public AppointmentRepository(ClinicApi api, ru.course.medklinik.data.cache.MemoryCache cache) {
        super(api, cache);
    }
    public void appointments(Callback<List<Appointment>> cb) {
        request("appointments", args(), r -> list(r, "data", Appointment::fromJson), cb);
    }
    public void doctors(Callback<List<Doctor>> cb) {
        request("doctors", args(), r -> list(r, "data", Doctor::fromJson), cb);
    }
    public void slots(Doctor doctor, LocalDate day, Callback<List<Slot>> cb) {
        request("slots", args("work", doctor.work_id, "day", day.toString()), r -> list(r, "data", Slot::fromJson), cb);
    }
    public void book(Doctor doctor, Account card, Slot slot, Long reschedule, String reason, Callback<Appointment> cb) {
        request("book", args("work", doctor.work_id, "start", slot.starts_at, "reason", reason, "card", card == null ? null : card.card_id, "reschedule", reschedule), r -> Appointment.fromJson(object(r, "data")).withDoctor(doctor), cb);
    }
    public void cancel(Appointment appointment, String reason, Callback<Boolean> cb) {
        request("cancel", args("appointment", appointment.appointment_id, "reason", reason), r -> true, cb);
    }
}
