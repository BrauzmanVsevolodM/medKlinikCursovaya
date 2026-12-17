package ru.course.medklinik.model;

public enum AppointmentStatus {
    SCHEDULED("scheduled"), COMPLETED("completed"), CANCELLED("cancelled"), NO_SHOW("no_show"), IN_PROGRESS("in_progress"), UNKNOWN("");
    public final String wire;
    AppointmentStatus(String wire) {
        this.wire = wire;
    }
    public static AppointmentStatus fromWire(String value) {
        for (AppointmentStatus s : values()) if (s.wire.equals(value)) return s;
        return UNKNOWN;
    }
    public static AppointmentStatus fromJson(org.json.JSONObject o) {
        return fromWire(Json.text(o, "status"));
    }
}
