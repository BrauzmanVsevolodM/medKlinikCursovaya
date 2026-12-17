package ru.course.medklinik.data.repository;

import java.util.List;
import ru.course.medklinik.data.remote.ClinicApi;
import ru.course.medklinik.data.cache.MemoryCache;
import ru.course.medklinik.model.HospitalDoctor;
import ru.course.medklinik.model.Inpatient;
import ru.course.medklinik.model.Ward;
import static ru.course.medklinik.model.Json.*;

public class HospitalRepository extends Repository {
    public HospitalRepository(ClinicApi api, MemoryCache cache) {
        super(api, cache);
    }
    public void inpatients(Callback<List<Inpatient>> cb) {
        request("inpatients", args(), r -> list(r, "data", Inpatient::fromJson), cb);
    }
    public void wards(Callback<List<Ward>> cb) {
        request("wards", args(), r -> list(r, "data", Ward::fromJson), cb);
    }
    public void doctors(Callback<List<HospitalDoctor>> cb) {
        request("hospital-doctors", args(), r -> list(r, "data", HospitalDoctor::fromJson), cb);
    }
    public void admit(Long card, Long ward, Long doctor, String reason, Callback<Boolean> cb) {
        request("admit", args("card", card, "ward", ward, "doctor", doctor, "reason", reason), r -> true, cb);
    }
    public void transfer(Long hospitalization, Long ward, Long doctor, Callback<Boolean> cb) {
        request("transfer", args("hospitalization", hospitalization, "ward", ward, "doctor", doctor), r -> true, cb);
    }
    public void discharge(Long hospitalization, String outcome, String recommendations, Callback<Boolean> cb) {
        request("discharge", args("hospitalization", hospitalization, "outcome", outcome, "recommendations", recommendations), r -> true, cb);
    }
}
