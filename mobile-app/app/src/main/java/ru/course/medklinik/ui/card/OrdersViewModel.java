package ru.course.medklinik.ui.card;

import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import ru.course.medklinik.data.repository.MedicalCardRepository;
import ru.course.medklinik.model.MedicalOrder;
import ru.course.medklinik.ui.common.StateViewModel;
import ru.course.medklinik.ui.common.UiState;

public final class OrdersViewModel extends StateViewModel<List<MedicalOrder>> {
    private final MedicalCardRepository repository;
    public boolean finished;
    public OrdersViewModel(MedicalCardRepository repository) {
        this.repository = repository;
    }
    public void choose(boolean finished) {
        if (this.finished == finished) return;
        this.finished = finished;
        state.setValue(UiState.loading());
    }
    public void load() {
        beginLoading();
        repository.orders(callback(items -> {
            List<MedicalOrder> selected = new ArrayList<>();
            for (MedicalOrder o : items) if ((o.status.equals("has_results") || o.status.equals("cancelled")) == finished) selected.add(o);
            state.setValue(UiState.success(Collections.unmodifiableList(selected)));
        }));
    }
}
