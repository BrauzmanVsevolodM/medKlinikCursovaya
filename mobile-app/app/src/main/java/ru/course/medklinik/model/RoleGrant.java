package ru.course.medklinik.model;

import java.io.Serializable;
import org.json.JSONObject;

public final class RoleGrant implements Serializable {
    public final String login;
    public final String name;
    public final String granted_at;
    public final String revoked_at;
    public final String first_name;
    public final String surname;
    private RoleGrant(JSONObject data) {
        login = Json.text(data, "login");
        name = Json.text(data, "name");
        granted_at = Json.text(data, "granted_at");
        revoked_at = Json.text(data, "revoked_at");
        first_name = Json.text(data, "first_name");
        surname = Json.text(data, "surname");
    }
    public static RoleGrant fromJson(JSONObject data) { return new RoleGrant(data); }
    public String fullName() { return (first_name + " " + surname).trim(); }
}
