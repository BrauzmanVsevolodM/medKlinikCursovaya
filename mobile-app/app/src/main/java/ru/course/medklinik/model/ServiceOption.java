package ru.course.medklinik.model;

import java.io.Serializable;
import org.json.JSONObject;

public final class ServiceOption implements Serializable {
    public final Long service_id;
    public final String name;
    private ServiceOption(JSONObject o) {
        service_id = Json.id(o, "service_id");
        name = Json.text(o, "name");
    }
    public static ServiceOption fromJson(JSONObject o) {
        return new ServiceOption(o);
    }
}
