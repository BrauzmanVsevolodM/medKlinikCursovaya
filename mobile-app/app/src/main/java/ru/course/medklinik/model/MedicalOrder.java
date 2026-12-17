package ru.course.medklinik.model;

import java.io.Serializable;
import org.json.JSONObject;

public final class MedicalOrder implements Serializable {
    public final String card_number;
    public final Long order_id;
    public final String name;
    public final String status;
    public final String first_name;
    public final String surname;
    public final String ordered_at;
    public final String completed_at;
    public final String method;
    public final String department;
    public final String reporter_first_name;
    public final String reporter_surname;
    public final String conclusion;
    public final String result;
    private MedicalOrder(JSONObject o) {
        card_number = Json.text(o, "card_number");
        order_id = Json.id(o, "order_id");
        name = Json.text(o, "name");
        status = Json.text(o, "status");
        first_name = Json.text(o, "first_name");
        surname = Json.text(o, "surname");
        ordered_at = Json.text(o, "ordered_at");
        completed_at = Json.text(o, "completed_at");
        method = Json.text(o, "method");
        department = Json.text(o, "department");
        reporter_first_name = Json.text(o, "reporter_first_name");
        reporter_surname = Json.text(o, "reporter_surname");
        conclusion = Json.text(o, "conclusion");
        result = Json.text(o, "result");
    }
    public static MedicalOrder fromJson(JSONObject o) {
        return new MedicalOrder(o);
    }
    public String fullName() {
        return (first_name + " " + surname).trim();
    }
}
