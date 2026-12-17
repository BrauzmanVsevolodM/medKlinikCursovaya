package ru.course.medklinik.model;

import java.io.Serializable;
import org.json.JSONObject;

public final class Inpatient implements Serializable {
    public final Long hospitalization_id;
    public final String admitted_at;
    public final String number;
    public final String department;
    public final String first_name;
    public final String surname;
    public final String card_number;
    public final String doctor_first_name;
    public final String doctor_surname;
    private Inpatient(JSONObject data) {
        hospitalization_id = Json.id(data, "hospitalization_id");
        admitted_at = Json.text(data, "admitted_at");
        number = Json.text(data, "number");
        department = Json.text(data, "department");
        first_name = Json.text(data, "first_name");
        surname = Json.text(data, "surname");
        card_number = Json.text(data, "card_number");
        doctor_first_name = Json.text(data, "doctor_first_name");
        doctor_surname = Json.text(data, "doctor_surname");
    }
    public static Inpatient fromJson(JSONObject data) { return new Inpatient(data); }
    public String fullName() { return (first_name + " " + surname).trim(); }
}
