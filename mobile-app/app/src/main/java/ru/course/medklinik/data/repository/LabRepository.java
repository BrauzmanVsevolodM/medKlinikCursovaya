package ru.course.medklinik.data.repository;

import java.util.List;
import ru.course.medklinik.data.remote.ClinicApi;
import ru.course.medklinik.data.cache.MemoryCache;
import ru.course.medklinik.model.LabOptions;
import static ru.course.medklinik.model.Json.*;

public class LabRepository extends Repository {
    public LabRepository(ClinicApi api, MemoryCache cache) {
        super(api, cache);
    }
    public void options(Callback<LabOptions> cb) {
        request("lab-options", args(), r -> LabOptions.fromJson(object(r, "data")), cb);
    }
    public void complete(Long order, Long work, String method, String conclusion, Callback<Boolean> cb) {
        request("lab-complete", args("order", order, "work", work, "method", method, "conclusion", conclusion), r -> true, cb);
    }
}
