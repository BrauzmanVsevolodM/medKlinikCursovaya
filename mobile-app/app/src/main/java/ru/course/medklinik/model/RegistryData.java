package ru.course.medklinik.model;

import java.io.Serializable;
import java.util.List;
import org.json.JSONObject;

public final class RegistryData implements Serializable {
    public final List<Account> patients;
    public final List<Appointment> appointments;
    private RegistryData(JSONObject data) {
        patients = Json.list(data, "patients", Account::fromJson);
        appointments = Json.list(data, "appointments", Appointment::fromJson);
    }
    public static RegistryData fromJson(JSONObject data) { return new RegistryData(data); }
}
