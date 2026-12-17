package ru.course.medklinik.ui.admin;

import ru.course.medklinik.model.Department;
import java.util.Map;
import java.util.List;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import ru.course.medklinik.model.OrganizationData;
import ru.course.medklinik.data.repository.AdminRepository;
import ru.course.medklinik.ui.common.StateViewModel;
import ru.course.medklinik.ui.common.UiState;

public final class OrganizationViewModel extends StateViewModel<OrganizationData> {
    private final AdminRepository repository;
    public boolean employees;
    public OrganizationViewModel(AdminRepository repository) {
        this.repository = repository;
    }
    public Map<String, List<Department>> departments(OrganizationData data) {
        Map<String, List<Department>> result = new LinkedHashMap<>();
        for (Department department : data.departments) {
            result.computeIfAbsent(department.building, key -> new ArrayList<>()).add(department);
        }
        return result;
    }
    @Override public void load() {
        beginLoading();
        repository.organization(callback(data -> state.setValue(UiState.success(data))));
    }
}
