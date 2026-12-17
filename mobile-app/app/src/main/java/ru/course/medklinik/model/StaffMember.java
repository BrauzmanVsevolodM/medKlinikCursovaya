package ru.course.medklinik.model;

import java.io.Serializable;
import org.json.JSONObject;

public final class StaffMember implements Serializable {
    public final String first_name;
    public final String surname;
    public final String position;
    public final String department;
    public final String started_at;
    private StaffMember(JSONObject data) {
        first_name = Json.text(data, "first_name");
        surname = Json.text(data, "surname");
        position = Json.text(data, "position");
        department = Json.text(data, "department");
        started_at = Json.text(data, "started_at");
    }
    public static StaffMember fromJson(JSONObject data) { return new StaffMember(data); }
    public String fullName() { return (first_name + " " + surname).trim(); }
}
