package ru.course.medklinik.data.repository;

import java.util.List;
import ru.course.medklinik.data.remote.ClinicApi;
import ru.course.medklinik.data.cache.MemoryCache;
import ru.course.medklinik.model.AuditData;
import ru.course.medklinik.model.OrganizationData;
import static ru.course.medklinik.model.Json.*;

public class AdminRepository extends Repository {
    public AdminRepository(ClinicApi api, MemoryCache cache) {
        super(api, cache);
    }
    public void organization(Callback<OrganizationData> cb) {
        request("organization", args(), r -> OrganizationData.fromJson(object(r, "data")), cb);
    }
    public void audit(Callback<AuditData> cb) {
        request("audit", args(), r -> AuditData.fromJson(object(r, "data")), cb);
    }
}
