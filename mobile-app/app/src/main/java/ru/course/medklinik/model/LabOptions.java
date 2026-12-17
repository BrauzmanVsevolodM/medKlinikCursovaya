package ru.course.medklinik.model;

import java.io.Serializable;
import java.util.List;
import org.json.JSONObject;

public final class LabOptions implements Serializable {
    public final List<MedicalOrder> pending;
    public final List<LabWork> work;
    private LabOptions(JSONObject data) {
        pending = Json.list(data, "pending", MedicalOrder::fromJson);
        work = Json.list(data, "work", LabWork::fromJson);
    }
    public static LabOptions fromJson(JSONObject data) { return new LabOptions(data); }
}
