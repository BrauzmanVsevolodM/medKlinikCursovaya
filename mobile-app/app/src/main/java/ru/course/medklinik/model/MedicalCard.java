package ru.course.medklinik.model;

import java.io.Serializable;
import java.util.List;
import org.json.JSONObject;

public final class MedicalCard implements Serializable {
    public final String blood_group, rh;
    public final List<Allergy> allergies;
    public final List<Diagnosis> diagnoses;
    private MedicalCard(JSONObject o) {
        JSONObject card = Json.object(o, "card");
        blood_group = Json.text(card, "blood_group");
        rh = Json.text(card, "rh");
        allergies = Json.list(o, "allergies", Allergy::fromJson);
        diagnoses = Json.list(o, "diagnoses", Diagnosis::fromJson);
    }
    public static MedicalCard fromJson(JSONObject o) {
        return new MedicalCard(o);
    }
}
