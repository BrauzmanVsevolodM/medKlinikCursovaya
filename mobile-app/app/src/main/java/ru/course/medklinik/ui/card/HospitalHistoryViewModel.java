package ru.course.medklinik.ui.card;

import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import ru.course.medklinik.data.repository.MedicalCardRepository;
import ru.course.medklinik.model.HospitalStay;
import ru.course.medklinik.model.WardPlacement;
import ru.course.medklinik.ui.common.StateViewModel;
import ru.course.medklinik.ui.common.UiState;

public final class HospitalHistoryViewModel extends StateViewModel<List<HospitalStay>> {
    private final MedicalCardRepository repository;
    public HospitalHistoryViewModel(MedicalCardRepository repository) {
        this.repository = repository;
    }
    public void load() {
        beginLoading();
        repository.hospitalHistory(callback(data -> {
            Map<Long, HospitalStay> stays = new LinkedHashMap<>();
            Map<Long, List<WardPlacement>> placements = new LinkedHashMap<>();
            for (HospitalStay row : data) {
                stays.putIfAbsent(row.hospitalization_id, row);
                placements.computeIfAbsent(row.hospitalization_id, key -> new ArrayList<>()).addAll(row.placements);
            }
            List<HospitalStay> grouped = new ArrayList<>();
            for (Map.Entry<Long, HospitalStay> entry : stays.entrySet()) {
                grouped.add(entry.getValue().withPlacements(placements.get(entry.getKey())));
            }
            state.setValue(UiState.success(Collections.unmodifiableList(grouped)));
        }));
    }
}
