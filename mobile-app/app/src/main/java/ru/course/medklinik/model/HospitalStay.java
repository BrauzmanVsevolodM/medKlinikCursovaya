package ru.course.medklinik.model;

import java.io.Serializable;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import org.json.JSONObject;

public final class HospitalStay implements Serializable {
    public final List<WardPlacement> placements;
    public final Long hospitalization_id;
    public final String discharged_at;
    public final String department;
    public final String admitted_at;
    public final String doctor_first_name;
    public final String doctor_surname;
    public final String number;
    public final String building;
    public final String started_at;
    public final String ended_at;
    private HospitalStay(JSONObject o) {
        placements = Collections.singletonList(WardPlacement.fromJson(o));
        hospitalization_id = Json.id(o, "hospitalization_id");
        discharged_at = Json.text(o, "discharged_at");
        department = Json.text(o, "department");
        admitted_at = Json.text(o, "admitted_at");
        doctor_first_name = Json.text(o, "doctor_first_name");
        doctor_surname = Json.text(o, "doctor_surname");
        number = Json.text(o, "number");
        building = Json.text(o, "building");
        started_at = Json.text(o, "started_at");
        ended_at = Json.text(o, "ended_at");
    }
    public static HospitalStay fromJson(JSONObject o) {
        return new HospitalStay(o);
    }
    private HospitalStay(HospitalStay stay, List<WardPlacement> placements) {
        hospitalization_id = stay.hospitalization_id;
        discharged_at = stay.discharged_at;
        department = stay.department;
        admitted_at = stay.admitted_at;
        doctor_first_name = stay.doctor_first_name;
        doctor_surname = stay.doctor_surname;
        number = stay.number;
        building = stay.building;
        started_at = stay.started_at;
        ended_at = stay.ended_at;
        this.placements = Collections.unmodifiableList(new ArrayList<>(placements));
    }
    public HospitalStay withPlacements(List<WardPlacement> placements) {
        return new HospitalStay(this, placements);
    }
}
