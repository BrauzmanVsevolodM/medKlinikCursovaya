package ru.course.medklinik.ui.lab;

import ru.course.medklinik.model.LabOptions;
import ru.course.medklinik.data.repository.LabRepository;
import ru.course.medklinik.ui.common.StateViewModel;
import ru.course.medklinik.ui.common.UiState;

public final class LabViewModel extends StateViewModel<LabOptions> {
    private final LabRepository repository;
    public LabViewModel(LabRepository repository) {
        this.repository = repository;
    }
    @Override public void load() {
        beginLoading();
        repository.options(callback(data -> state.setValue(UiState.success(data))));
    }
}
