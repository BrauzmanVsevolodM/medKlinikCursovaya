package ru.course.medklinik.model;

import java.io.Serializable;
import java.util.List;
import org.json.JSONObject;

public final class VisitOptions implements Serializable {
    public final List<DiagnosisOption> diagnoses;
    public final List<ServiceOption> services;
    private VisitOptions(JSONObject o) {
        diagnoses = Json.list(o, "diagnoses", DiagnosisOption::fromJson);
        services = Json.list(o, "services", ServiceOption::fromJson);
    }
    public static VisitOptions fromJson(JSONObject o) {
        return new VisitOptions(o);
    }
}
