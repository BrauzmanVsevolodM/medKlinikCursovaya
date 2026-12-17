package ru.course.medklinik.model;

import java.io.Serializable;
import org.json.JSONObject;

public final class Diagnosis implements Serializable {
    public final String icd_code;
    public final String name;
    public final String recorded_at;
    public final String first_name;
    public final String surname;
    private Diagnosis(JSONObject o) {
        icd_code = Json.text(o, "icd_code");
        name = Json.text(o, "name");
        recorded_at = Json.text(o, "recorded_at");
        first_name = Json.text(o, "first_name");
        surname = Json.text(o, "surname");
    }
    public static Diagnosis fromJson(JSONObject o) {
        return new Diagnosis(o);
    }
    public String fullName() {
        return (first_name + " " + surname).trim();
    }
}
