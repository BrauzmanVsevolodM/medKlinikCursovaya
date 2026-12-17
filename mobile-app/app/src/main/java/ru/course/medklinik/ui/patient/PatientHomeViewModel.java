package ru.course.medklinik.ui.patient;

import androidx.lifecycle.LiveData;
import androidx.lifecycle.MutableLiveData;
import java.time.Clock;
import java.time.OffsetDateTime;
import java.util.List;
import ru.course.medklinik.data.repository.AppointmentRepository;
import ru.course.medklinik.data.repository.Callback;
import ru.course.medklinik.data.repository.MedicalCardRepository;
import ru.course.medklinik.model.Appointment;
import ru.course.medklinik.model.AppointmentStatus;
import ru.course.medklinik.model.MedicalOrder;
import ru.course.medklinik.ui.common.StateViewModel;
import ru.course.medklinik.ui.common.UiState;

public final class PatientHomeViewModel extends StateViewModel<Appointment> {
    private final AppointmentRepository appointments;
    private final MedicalCardRepository cards;
    private final Clock clock;
    private final MutableLiveData<UiState<MedicalOrder>> result = new MutableLiveData<>();
    public PatientHomeViewModel(AppointmentRepository appointments, MedicalCardRepository cards, Clock clock) {
        this.appointments = appointments;
        this.cards = cards;
        this.clock = clock;
    }
    public LiveData<UiState<MedicalOrder>> result() {
        return result;
    }
    public void load() {
        boolean forced = forceRefresh;
        int[] pending = {2};
        Runnable complete = () -> {
            if (--pending[0] == 0) finishRefresh();
        };
        beginLoading();
        appointments.appointments(callback(items -> {
            Appointment next = null;
            for (Appointment a : items) {
                try {
                    if (a.status == AppointmentStatus.SCHEDULED && OffsetDateTime.parse(a.planned_at).toInstant().isAfter(clock.instant()) && (next == null || OffsetDateTime.parse(a.planned_at).isBefore(OffsetDateTime.parse(next.planned_at)))) next = a;
                }
                catch (RuntimeException ignored) {
                }
            }
            state.setValue(UiState.success(next));
        }, complete));
        cards.orders(new Callback<List<MedicalOrder>>() {
            public boolean forceRefresh() { return forced; }
            public void onComplete() { complete.run(); }
            public void onSuccess(List<MedicalOrder> items) {
                for (MedicalOrder o : items) if (!o.completed_at.isEmpty()) {
                    result.setValue(UiState.success(o));
                    return;
                }
                result.setValue(UiState.success(null));
            }
            public void onError(ru.course.medklinik.data.remote.ApiError error) {
                if (error.status == 401) fail(error);
                else if (result.getValue() != null && result.getValue().status == UiState.Status.SUCCESS) emit("refreshError", error);
                else result.setValue(UiState.error(error));
            }
        });
    }
}
