package ru.course.medklinik.model;

public enum Role {
    PATIENT, DOCTOR, REGISTRAR, LAB, ADMIN;
    public static Role fromJson(org.json.JSONObject o) {
        return valueOf(Json.text(o, "code"));
    }
}
