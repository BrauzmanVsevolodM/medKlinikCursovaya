package ru.course.medklinik.ui.admin;

import ru.course.medklinik.model.AuditData;
import ru.course.medklinik.data.repository.AdminRepository;
import ru.course.medklinik.ui.common.StateViewModel;
import ru.course.medklinik.ui.common.UiState;

public final class AuditViewModel extends StateViewModel<AuditData> {
    private final AdminRepository repository;
    public AuditViewModel(AdminRepository repository) {
        this.repository = repository;
    }
    @Override public void load() {
        beginLoading();
        repository.audit(callback(data -> state.setValue(UiState.success(data))));
    }
}
