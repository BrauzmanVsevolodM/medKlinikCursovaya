package ru.course.medklinik.model;

import java.io.Serializable;
import org.json.JSONObject;

public final class Doctor implements Serializable {
    public final Long work_id;
    public final String first_name;
    public final String surname;
    public final String specialty;
    public final String department;
    public final String building;
    private Doctor(JSONObject o) {
        work_id = Json.id(o, "work_id");
        first_name = Json.text(o, "first_name");
        surname = Json.text(o, "surname");
        specialty = Json.text(o, "specialty");
        department = Json.text(o, "department");
        building = Json.text(o, "building");
    }
    public static Doctor fromJson(JSONObject o) {
        return new Doctor(o);
    }
    public String fullName() {
        return (first_name + " " + surname).trim();
    }
}
