package ru.course.medklinik.data.repository;

import java.util.List;
import ru.course.medklinik.data.remote.ClinicApi;
import ru.course.medklinik.model.HospitalStay;
import ru.course.medklinik.model.MedicalCard;
import ru.course.medklinik.model.MedicalOrder;
import static ru.course.medklinik.model.Json.*;

public class MedicalCardRepository extends Repository {
    public MedicalCardRepository(ClinicApi api) {
        super(api);
    }
    public MedicalCardRepository(ClinicApi api, ru.course.medklinik.data.cache.MemoryCache cache) {
        super(api, cache);
    }
    public void card(Callback<MedicalCard> cb) {
        request("card", args(), r -> MedicalCard.fromJson(object(r, "data")), cb);
    }
    public void orders(Callback<List<MedicalOrder>> cb) {
        request("orders", args(), r -> list(r, "data", MedicalOrder::fromJson), cb);
    }
    public void hospitalHistory(Callback<List<HospitalStay>> cb) {
        request("hospital-history", args(), r -> list(r, "data", HospitalStay::fromJson), cb);
    }
}
