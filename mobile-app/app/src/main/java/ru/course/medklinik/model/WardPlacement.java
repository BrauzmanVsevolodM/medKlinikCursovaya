package ru.course.medklinik.model;

import java.io.Serializable;
import org.json.JSONObject;

public final class WardPlacement implements Serializable {
    public final String number;
    public final String building;
    public final String started_at;
    public final String ended_at;
    private WardPlacement(JSONObject o) {
        number = Json.text(o, "number");
        building = Json.text(o, "building");
        started_at = Json.text(o, "started_at");
        ended_at = Json.text(o, "ended_at");
    }
    public static WardPlacement fromJson(JSONObject o) {
        return new WardPlacement(o);
    }
}
