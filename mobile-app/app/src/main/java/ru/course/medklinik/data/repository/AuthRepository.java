package ru.course.medklinik.data.repository;

import ru.course.medklinik.data.Session;
import ru.course.medklinik.data.remote.ApiError;
import ru.course.medklinik.data.remote.ClinicApi;
import ru.course.medklinik.model.LoginResult;
import static ru.course.medklinik.model.Json.*;

public class AuthRepository extends Repository {
    private final Session session;
    public AuthRepository(ClinicApi api, Session session) {
        super(api);
        this.session = session;
    }
    public AuthRepository(ClinicApi api, Session session, ru.course.medklinik.data.cache.MemoryCache cache) {
        super(api, cache);
        this.session = session;
    }
    public void login(String login, String password, Callback<LoginResult> cb) {
        cache.clear();
        request("login", args("login", login, "password", password), LoginResult::fromJson, new Callback<LoginResult>() {
            public void onSuccess(LoginResult result) {
                session.login(result);
                cb.onSuccess(result);
            }
            public void onError(ApiError error) {
                cb.onError(error);
            }
        });
    }
    public void logout() {
        if (session.isLoggedIn()) api.post("logout", args(), r -> {
        }, (s, m) -> {
        });
        cache.clear();
        session.clear();
    }
    public String serverAddress() {
        return api.serverAddress();
    }
    public boolean saveServerAddress(String address) {
        return api.saveServerAddress(address);
    }
}
