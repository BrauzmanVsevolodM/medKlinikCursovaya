package ru.course.medklinik.model;

import java.io.Serializable;
import org.json.JSONObject;

public final class AuditEntry implements Serializable {
    public final String happened_at;
    public final String database_login;
    public final String table_name;
    public final String operation;
    private AuditEntry(JSONObject data) {
        happened_at = Json.text(data, "happened_at");
        database_login = Json.text(data, "database_login");
        table_name = Json.text(data, "table_name");
        operation = Json.text(data, "operation");
    }
    public static AuditEntry fromJson(JSONObject data) { return new AuditEntry(data); }

}
