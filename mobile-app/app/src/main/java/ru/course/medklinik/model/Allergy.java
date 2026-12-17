package ru.course.medklinik.model;

import java.io.Serializable;
import org.json.JSONObject;

public final class Allergy implements Serializable {
    public final String name;
    public final String reaction;
    private Allergy(JSONObject o) {
        name = Json.text(o, "name");
        reaction = Json.text(o, "reaction");
    }
    public static Allergy fromJson(JSONObject o) {
        return new Allergy(o);
    }
}
