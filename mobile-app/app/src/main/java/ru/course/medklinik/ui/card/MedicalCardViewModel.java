package ru.course.medklinik.ui.card;

import ru.course.medklinik.data.repository.MedicalCardRepository;
import ru.course.medklinik.model.MedicalCard;
import ru.course.medklinik.ui.common.StateViewModel;
import ru.course.medklinik.ui.common.UiState;

public final class MedicalCardViewModel extends StateViewModel<MedicalCard> {
    private final MedicalCardRepository repository;
    public MedicalCardViewModel(MedicalCardRepository repository) {
        this.repository = repository;
    }
    public void load() {
        beginLoading();
        repository.card(callback(data -> state.setValue(UiState.success(data))));
    }
}
