package ru.course.medklinik.model;

import java.io.Serializable;
import org.json.JSONObject;

public final class Organization implements Serializable {
    public final String name;
    public final String phone;
    public final String email;
    private Organization(JSONObject data) {
        name = Json.text(data, "name");
        phone = Json.text(data, "phone");
        email = Json.text(data, "email");
    }
    public static Organization fromJson(JSONObject data) { return new Organization(data); }

}
