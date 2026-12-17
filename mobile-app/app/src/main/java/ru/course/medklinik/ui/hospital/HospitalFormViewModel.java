package ru.course.medklinik.ui.hospital;

import java.util.Collections;
import java.util.List;
import java.util.Objects;
import ru.course.medklinik.model.HospitalDoctor;
import ru.course.medklinik.model.Ward;
import ru.course.medklinik.data.repository.HospitalRepository;
import ru.course.medklinik.ui.common.FormViewModel;
import ru.course.medklinik.ui.common.UiState;

public final class HospitalFormViewModel extends FormViewModel<List<Ward>> {
    private final HospitalRepository repository;
    public List<HospitalDoctor> doctors = Collections.emptyList();
    private List<Ward> wards = Collections.emptyList();
    private boolean wardsLoaded, doctorsLoaded;
    public Long wardId, doctorId;
    public int outcome;
    public String reason = "", recommendations = "";
    public HospitalFormViewModel(HospitalRepository repository) {
        this.repository = repository;
    }
    @Override public void load() {
        beginLoading();
        repository.wards(callback(items -> {
            wards = items;
            wardsLoaded = true;
            publish();
        }));
        repository.doctors(callback(items -> {
            doctors = items;
            doctorsLoaded = true;
            publish();
        }));
    }
    private void publish() {
        if (wardsLoaded && doctorsLoaded) state.setValue(UiState.success(wards));
    }
    public int wardIndex(List<Ward> values) {
        for (int i = 0; i < values.size(); i++) if (Objects.equals(wardId, values.get(i).ward_id)) return i;
        return 0;
    }
    public int doctorIndex() {
        for (int i = 0; i < doctors.size(); i++) if (Objects.equals(doctorId, doctors.get(i).work_id)) return i + 1;
        return 0;
    }
    public void save(String mode, Long card, Long hospitalization, Long room, Long physician) {
        if (!mode.equals("discharge") && room == null) {
            emit("toast", "Выберите палату");
            return;
        }
        if (mode.equals("admit") && reason.trim().isEmpty()) {
            invalid("Заполните обязательные поля");
            return;
        }
        if (!beginSubmit()) return;
        if (mode.equals("admit")) repository.admit(card, room, physician, reason.trim(), submitted(ok -> emit("hospitalSaved", null)));
        else if (mode.equals("transfer")) repository.transfer(hospitalization, room, physician, submitted(ok -> emit("hospitalSaved", null)));
        else repository.discharge(hospitalization, new String[]{"improved", "recovered", "unchanged"}[outcome], recommendations.trim(), submitted(ok -> emit("hospitalSaved", null)));
    }
}
