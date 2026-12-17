package ru.course.medklinik.data.repository;

import java.util.List;
import ru.course.medklinik.data.remote.ClinicApi;
import ru.course.medklinik.data.cache.MemoryCache;
import ru.course.medklinik.model.Account;
import ru.course.medklinik.model.RegistryData;
import static ru.course.medklinik.model.Json.*;

public class RegistryRepository extends Repository {
    public RegistryRepository(ClinicApi api, MemoryCache cache) {
        super(api, cache);
    }
    public void registry(Callback<RegistryData> cb) {
        request("registry", args(), r -> RegistryData.fromJson(object(r, "data")), cb);
    }
    public void register(String surname, String name, String patronymic, String birth, String sex, String phone, String email, Callback<Account> cb) {
        request("register", args("surname", surname, "name", name, "patronymic", patronymic, "birth", birth, "sex", sex, "phone", phone, "email", email), r -> Account.fromJson(object(r, "data")), cb);
    }
}
