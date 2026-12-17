package ru.course.medklinik.ui.hospital;

import ru.course.medklinik.model.Inpatient;
import ru.course.medklinik.data.repository.HospitalRepository;
import ru.course.medklinik.ui.common.StateViewModel;
import ru.course.medklinik.ui.common.UiState;

public final class InpatientsViewModel extends StateViewModel<java.util.List<Inpatient>> {
    private final HospitalRepository repository;
    public String query = "";
    public InpatientsViewModel(HospitalRepository repository) {
        this.repository = repository;
    }
    public java.util.List<Inpatient> filtered() {
        java.util.List<Inpatient> result = new java.util.ArrayList<>();
        if (state.getValue() == null || state.getValue().data == null) return result;
        String term = query.trim().toLowerCase(java.util.Locale.forLanguageTag("ru-RU"));
        for (Inpatient patient : state.getValue().data) {
            if ((patient.fullName() + " " + patient.number).toLowerCase(java.util.Locale.forLanguageTag("ru-RU")).contains(term)) result.add(patient);
        }
        return java.util.Collections.unmodifiableList(result);
    }
    @Override public void load() {
        beginLoading();
        repository.inpatients(callback(data -> state.setValue(UiState.success(data))));
    }
}
