package ru.course.medklinik.model;

import java.io.Serializable;
import org.json.JSONObject;

public final class Ward implements Serializable {
    public final Long ward_id;
    public final String number;
    public final String department;
    public final String building;
    private Ward(JSONObject data) {
        ward_id = Json.id(data, "ward_id");
        number = Json.text(data, "number");
        department = Json.text(data, "department");
        building = Json.text(data, "building");
    }
    public static Ward fromJson(JSONObject data) { return new Ward(data); }

}
