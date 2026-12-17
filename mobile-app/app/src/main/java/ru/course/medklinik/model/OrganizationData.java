package ru.course.medklinik.model;

import java.io.Serializable;
import java.util.List;
import org.json.JSONObject;

public final class OrganizationData implements Serializable {
    public final Organization organization;
    public final List<Department> departments;
    public final List<StaffMember> staff;
    private OrganizationData(JSONObject data) {
        organization = Organization.fromJson(Json.object(data, "organization"));
        departments = Json.list(data, "departments", Department::fromJson);
        staff = Json.list(data, "staff", StaffMember::fromJson);
    }
    public static OrganizationData fromJson(JSONObject data) { return new OrganizationData(data); }
}
