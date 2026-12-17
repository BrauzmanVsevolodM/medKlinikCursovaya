package ru.course.medklinik.model;

import java.io.Serializable;
import org.json.JSONObject;

public final class Slot implements Serializable {
    public final String starts_at;
    private Slot(JSONObject o) {
        starts_at = Json.text(o, "starts_at");
    }
    public static Slot fromJson(JSONObject o) {
        return new Slot(o);
    }
}
