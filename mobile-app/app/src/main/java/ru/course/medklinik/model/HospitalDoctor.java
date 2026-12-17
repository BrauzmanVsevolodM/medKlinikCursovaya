package ru.course.medklinik.model;

import java.io.Serializable;
import org.json.JSONObject;

public final class HospitalDoctor implements Serializable {
    public final Long work_id;
    public final String first_name;
    public final String surname;
    public final String department;
    private HospitalDoctor(JSONObject data) {
        work_id = Json.id(data, "work_id");
        first_name = Json.text(data, "first_name");
        surname = Json.text(data, "surname");
        department = Json.text(data, "department");
    }
    public static HospitalDoctor fromJson(JSONObject data) { return new HospitalDoctor(data); }
    public String fullName() { return (first_name + " " + surname).trim(); }
}
