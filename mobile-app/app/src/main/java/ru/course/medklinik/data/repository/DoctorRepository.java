package ru.course.medklinik.data.repository;

import java.time.LocalDate;
import java.util.List;
import ru.course.medklinik.data.remote.ClinicApi;
import ru.course.medklinik.model.Appointment;
import ru.course.medklinik.model.AppointmentStatus;
import ru.course.medklinik.model.VisitOptions;
import static ru.course.medklinik.model.Json.*;

public class DoctorRepository extends Repository {
    public DoctorRepository(ClinicApi api) {
        super(api);
    }
    public DoctorRepository(ClinicApi api, ru.course.medklinik.data.cache.MemoryCache cache) {
        super(api, cache);
    }
    public void day(LocalDate date, Callback<List<Appointment>> cb) {
        request("day", args("day", date.toString()), r -> list(r, "data", Appointment::fromJson), cb);
    }
    public void visitStart(Appointment a, Callback<Appointment> cb) {
        request("visit-start", args("appointment", a.appointment_id), r -> a.withStatus(AppointmentStatus.IN_PROGRESS), cb);
    }
    public void visitOptions(Callback<VisitOptions> cb) {
        request("visit-options", args(), r -> VisitOptions.fromJson(object(r, "data")), cb);
    }
    public void visitFinish(Appointment a, String complaints, String examination, String recommendations, String result, Long diagnosis, Long service, Callback<Boolean> cb) {
        request("visit-finish", args("appointment", a.appointment_id, "complaints", complaints, "examination", examination, "recommendations", recommendations, "result", result, "diagnosis", diagnosis, "service", service), r -> true, cb);
    }
}
