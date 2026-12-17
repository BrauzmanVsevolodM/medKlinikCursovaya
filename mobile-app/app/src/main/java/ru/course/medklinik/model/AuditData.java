package ru.course.medklinik.model;

import java.io.Serializable;
import java.util.List;
import org.json.JSONObject;

public final class AuditData implements Serializable {
    public final List<RoleGrant> roles;
    public final List<AuditEntry> log;
    private AuditData(JSONObject data) {
        roles = Json.list(data, "roles", RoleGrant::fromJson);
        log = Json.list(data, "log", AuditEntry::fromJson);
    }
    public static AuditData fromJson(JSONObject data) { return new AuditData(data); }
}
