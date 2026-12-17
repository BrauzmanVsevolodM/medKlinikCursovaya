package ru.course.medklinik.model;

import java.io.Serializable;
import java.util.Collections;
import java.util.HashSet;
import java.util.Set;
import org.json.JSONObject;

public final class LoginResult implements Serializable {
    public final String token;
    public final Account account;
    public final Set<Role> roles;
    private LoginResult(JSONObject o) {
        token = Json.text(o, "token");
        account = Account.fromJson(Json.object(o, "account"));
        Set<Role> found = new HashSet<>();
        for (Role r : Json.list(o, "roles", Role::fromJson)) found.add(r);
        roles = Collections.unmodifiableSet(found);
    }
    public static LoginResult fromJson(JSONObject o) {
        return new LoginResult(o);
    }
}
