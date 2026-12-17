package ru.course.medklinik.ui.registry;

import ru.course.medklinik.model.Account;
import ru.course.medklinik.model.RegistryData;
import ru.course.medklinik.data.repository.RegistryRepository;
import ru.course.medklinik.ui.common.StateViewModel;
import ru.course.medklinik.ui.common.UiState;

public final class RegistryViewModel extends StateViewModel<RegistryData> {
    private final RegistryRepository repository;
    public String query = "";
    public RegistryViewModel(RegistryRepository repository) {
        this.repository = repository;
    }
    public java.util.List<Account> filtered() {
        java.util.List<Account> result = new java.util.ArrayList<>();
        if (state.getValue() == null || state.getValue().data == null) return result;
        String term = query.trim().toLowerCase(java.util.Locale.forLanguageTag("ru-RU"));
        for (Account patient : state.getValue().data.patients) {
            if ((patient.fullName() + " " + patient.card_number).toLowerCase(java.util.Locale.forLanguageTag("ru-RU")).contains(term)) {
                result.add(patient);
                if (result.size() == 20) break;
            }
        }
        return java.util.Collections.unmodifiableList(result);
    }
    @Override public void load() {
        beginLoading();
        repository.registry(callback(data -> state.setValue(UiState.success(data))));
    }
}
