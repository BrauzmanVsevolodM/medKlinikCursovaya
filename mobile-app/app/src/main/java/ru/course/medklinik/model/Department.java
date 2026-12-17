package ru.course.medklinik.model;

import java.io.Serializable;
import org.json.JSONObject;

public final class Department implements Serializable {
    public final String building;
    public final String name;
    public final String kind;
    public final Long wards;
    private Department(JSONObject data) {
        building = Json.text(data, "building");
        name = Json.text(data, "name");
        kind = Json.text(data, "kind");
        wards = Json.id(data, "wards");
    }
    public static Department fromJson(JSONObject data) { return new Department(data); }

}
