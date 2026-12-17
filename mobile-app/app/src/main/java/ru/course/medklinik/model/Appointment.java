package ru.course.medklinik.model;

import java.io.Serializable;
import org.json.JSONObject;

public final class Appointment implements Serializable {
    public final Long appointment_id;
    public final Long card_id;
    public final String first_name;
    public final String surname;
    public final String specialty;
    public final String building;
    public final String department;
    public final String planned_at;
    public final String complaints;
    public final String card_number;
    public final int duration_minutes;
    public final AppointmentStatus status;
    private Appointment(JSONObject o) {
        appointment_id = Json.id(o, "appointment_id");
        card_id = Json.id(o, "card_id");
        first_name = Json.text(o, "first_name");
        surname = Json.text(o, "surname");
        specialty = Json.text(o, "specialty");
        building = Json.text(o, "building");
        department = Json.text(o, "department");
        planned_at = Json.text(o, "planned_at");
        complaints = Json.text(o, "complaints");
        card_number = Json.text(o, "card_number");
        duration_minutes = o.optInt("duration_minutes", 30);
        status = AppointmentStatus.fromWire(Json.text(o, "status"));
    }
    public static Appointment fromJson(JSONObject o) {
        return new Appointment(o);
    }
    public String fullName() {
        return (first_name + " " + surname).trim();
    }
    private Appointment(Appointment a, Doctor d) {
        appointment_id = a.appointment_id;
        card_id = a.card_id;
        first_name = d.first_name;
        surname = d.surname;
        specialty = d.specialty;
        building = d.building;
        department = d.department;
        planned_at = a.planned_at;
        complaints = a.complaints;
        card_number = a.card_number;
        duration_minutes = a.duration_minutes;
        status = a.status;
    }
    public Appointment withDoctor(Doctor d) {
        return new Appointment(this, d);
    }
    public Appointment withStatus(AppointmentStatus s) {
        return fromJson(Json.args("appointment_id", appointment_id, "card_id", card_id, "first_name", first_name, "surname", surname, "specialty", specialty, "building", building, "department", department, "planned_at", planned_at, "complaints", complaints, "card_number", card_number, "duration_minutes", duration_minutes, "status", s.wire));
    }
}
