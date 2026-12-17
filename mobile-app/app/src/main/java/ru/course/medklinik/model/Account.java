package ru.course.medklinik.model;

import java.io.Serializable;
import org.json.JSONObject;

public final class Account implements Serializable {
    public final Long patient_id;
    public final Long card_id;
    public final String first_name;
    public final String surname;
    public final String card_number;
    public final String birth_date;
    public final String phone;
    public final String email;
    private Account(JSONObject o) {
        patient_id = Json.id(o, "patient_id");
        card_id = Json.id(o, "card_id");
        first_name = Json.text(o, "first_name");
        surname = Json.text(o, "surname");
        card_number = Json.text(o, "card_number");
        birth_date = Json.text(o, "birth_date");
        phone = Json.text(o, "phone");
        email = Json.text(o, "email");
    }
    public static Account fromJson(JSONObject o) {
        return new Account(o);
    }
    public String fullName() {
        return (first_name + " " + surname).trim();
    }
}
