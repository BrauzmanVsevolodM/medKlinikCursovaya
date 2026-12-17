package ru.course.medklinik.ui.patient;

import java.time.Clock;
import java.time.OffsetDateTime;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import ru.course.medklinik.data.repository.AppointmentRepository;
import ru.course.medklinik.model.Appointment;
import ru.course.medklinik.model.AppointmentStatus;
import ru.course.medklinik.ui.common.StateViewModel;
import ru.course.medklinik.ui.common.UiState;

public final class AppointmentsViewModel extends StateViewModel<List<Appointment>> {
    private final AppointmentRepository repository;
    private final Clock clock;
    public boolean past;
    public AppointmentsViewModel(AppointmentRepository repository, Clock clock) {
        this.repository = repository;
        this.clock = clock;
    }
    public boolean upcoming(Appointment a) {
        try {
            return a.status == AppointmentStatus.SCHEDULED && OffsetDateTime.parse(a.planned_at).toInstant().isAfter(clock.instant());
        }
        catch (RuntimeException e) {
            return false;
        }
    }
    public List<Appointment> select(List<Appointment> data, boolean past) {
        List<Appointment> selected = new ArrayList<>();
        for (Appointment a : data) if (upcoming(a) != past) selected.add(a);
        if (!past) Collections.reverse(selected);
        return Collections.unmodifiableList(selected);
    }
    public void choose(boolean past) {
        if (this.past == past) return;
        this.past = past;
        state.setValue(UiState.loading());
    }
    public void load() {
        beginLoading();
        repository.appointments(callback(data -> state.setValue(UiState.success(select(data, past)))));
    }
}
