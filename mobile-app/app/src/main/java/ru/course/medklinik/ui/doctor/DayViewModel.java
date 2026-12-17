package ru.course.medklinik.ui.doctor;

import java.time.Clock;
import java.time.LocalDate;
import java.util.List;
import ru.course.medklinik.data.repository.Callback;
import ru.course.medklinik.data.repository.DoctorRepository;
import ru.course.medklinik.model.Appointment;
import ru.course.medklinik.model.AppointmentStatus;
import ru.course.medklinik.ui.common.StateViewModel;
import ru.course.medklinik.ui.common.UiState;

public final class DayViewModel extends StateViewModel<List<Appointment>> {
    private final DoctorRepository repository;
    public LocalDate date;
    private long request;
    private LocalDate loadedDate;
    public DayViewModel(DoctorRepository repository, Clock clock) {
        this.repository = repository;
        date = LocalDate.now(clock);
    }
    public int count(List<Appointment> data, AppointmentStatus status) {
        int n = 0;
        for (Appointment a : data) if (a.status == status) n++;
        return n;
    }
    public void load() {
        long current = ++request;
        if (!date.equals(loadedDate)) state.setValue(null);
        loadedDate = date;
        beginLoading();
        boolean forced = forceRefresh;
        forceRefresh = false;
        repository.day(date, new Callback<List<Appointment>>() {
            public boolean forceRefresh() { return forced; }
            public void onComplete() { finishRefresh(); }
            public void onSuccess(List<Appointment> items) {
                if (current == request) state.setValue(UiState.success(items));
            }
            public void onError(ru.course.medklinik.data.remote.ApiError error) {
                if (current == request) readError(error);
            }
        });
    }
}
