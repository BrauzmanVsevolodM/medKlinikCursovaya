package ru.course.medklinik.ui.booking;

import java.time.Clock;
import java.time.OffsetDateTime;
import ru.course.medklinik.data.repository.AppointmentRepository;
import ru.course.medklinik.model.Appointment;
import ru.course.medklinik.model.AppointmentStatus;
import ru.course.medklinik.ui.common.StateViewModel;
import ru.course.medklinik.ui.common.UiState;

public final class TicketViewModel extends StateViewModel<Boolean> {
    private final AppointmentRepository repository;
    private final Clock clock;
    private boolean cancelled;
    public TicketViewModel(AppointmentRepository repository, Clock clock) {
        this.repository = repository;
        this.clock = clock;
    }
    public boolean future(Appointment a) {
        try {
            return a.status == AppointmentStatus.SCHEDULED && OffsetDateTime.parse(a.planned_at).toInstant().isAfter(clock.instant());
        }
        catch (RuntimeException e) {
            return false;
        }
    }
    public void cancel(Appointment a, String reason) {
        if (loading() || cancelled) return;
        if (reason.trim().isEmpty()) {
            invalid("Укажите причину");
            return;
        }
        state.setValue(UiState.loading());
        repository.cancel(a, reason, operation(ok -> {
            cancelled = true;
            state.setValue(UiState.success(ok));
            emit("cancelled", null);
        }));
    }
}
