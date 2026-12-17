package ru.course.medklinik.model;

import java.io.Serializable;
import org.json.JSONObject;

public final class DiagnosisOption implements Serializable {
    public final Long diagnosis_id;
    public final String icd_code;
    public final String name;
    private DiagnosisOption(JSONObject o) {
        diagnosis_id = Json.id(o, "diagnosis_id");
        icd_code = Json.text(o, "icd_code");
        name = Json.text(o, "name");
    }
    public static DiagnosisOption fromJson(JSONObject o) {
        return new DiagnosisOption(o);
    }
}
