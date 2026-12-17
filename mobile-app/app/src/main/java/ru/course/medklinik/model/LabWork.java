package ru.course.medklinik.model;

import java.io.Serializable;
import org.json.JSONObject;

public final class LabWork implements Serializable {
    public final Long work_id;
    public final Long department_id;
    public final String department;
    private LabWork(JSONObject data) {
        work_id = Json.id(data, "work_id");
        department_id = Json.id(data, "department_id");
        department = Json.text(data, "department");
    }
    public static LabWork fromJson(JSONObject data) { return new LabWork(data); }

}
