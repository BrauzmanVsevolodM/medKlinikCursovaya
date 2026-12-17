package ru.course.medklinik.data.repository;

import java.util.List;
import ru.course.medklinik.data.remote.ClinicApi;
import ru.course.medklinik.data.cache.MemoryCache;
import ru.course.medklinik.model.Account;
import static ru.course.medklinik.model.Json.*;

public class ProfileRepository extends Repository {
    public ProfileRepository(ClinicApi api, MemoryCache cache) {
        super(api, cache);
    }
    public void profile(Callback<Account> cb) {
        request("profile", args(), r -> Account.fromJson(object(r, "data")), cb);
    }
    public void contacts(String phone, String email, Callback<Boolean> cb) {
        request("contacts", args("phone", phone, "email", email), r -> true, cb);
    }
}
