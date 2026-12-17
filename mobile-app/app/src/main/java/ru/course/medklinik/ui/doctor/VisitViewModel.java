package ru.course.medklinik.ui.doctor;

import androidx.lifecycle.LiveData;
import androidx.lifecycle.MutableLiveData;
import java.util.Objects;
import ru.course.medklinik.data.repository.Callback;
import ru.course.medklinik.data.repository.DoctorRepository;
import ru.course.medklinik.model.Appointment;
import ru.course.medklinik.model.AppointmentStatus;
import ru.course.medklinik.model.VisitOptions;
import ru.course.medklinik.ui.common.StateViewModel;
import ru.course.medklinik.ui.common.UiState;

public final class VisitViewModel extends StateViewModel<Appointment> {
    private final DoctorRepository repository;
    private final MutableLiveData<UiState<VisitOptions>> options = new MutableLiveData<>();
    private boolean starting, finishing, finished;
    private long generation;
    private long optionsRequest;
    public Appointment appointment;
    public Long diagnosis, service;
    public String complaints = "", examination = "", recommendations = "", summary = "";
    public VisitViewModel(DoctorRepository repository) {
        this.repository = repository;
    }
    public LiveData<UiState<VisitOptions>> options() {
        return options;
    }
    public void init(Appointment a) {
        if (appointment == null || !Objects.equals(appointment.appointment_id, a.appointment_id)) {
            begin(a);
        }
    }
    public void begin(Appointment a) {
        generation++;
        optionsRequest++;
        appointment = a;
        complaints = a.complaints;
        examination = "";
        recommendations = "";
        summary = "";
        diagnosis = null;
        service = null;
        finished = false;
        finishing = false;
        starting = false;
        events.setValue(null);
        options.setValue(null);
        state.setValue(UiState.success(appointment));
    }
    public void start() {
        if (starting || appointment.status != AppointmentStatus.SCHEDULED) return;
        starting = true;
        long request = generation;
        repository.visitStart(appointment, new Callback<Appointment>() {
            public void onSuccess(Appointment a) {
                if (request != generation) return;
                starting = false;
                appointment = a;
                state.setValue(UiState.success(a));
            }
            public void onError(ru.course.medklinik.data.remote.ApiError error) {
                if (request != generation) return;
                starting = false;
                fail(error);
            }
        });
    }
    public void conclude(String complaints, String examination) {
        this.complaints = complaints;
        this.examination = examination;
        emit("finish", appointment);
    }
    public void loadOptions() {
        long request = ++optionsRequest;
        options.setValue(UiState.loading());
        repository.visitOptions(new Callback<VisitOptions>() {
            public void onSuccess(VisitOptions data) {
                if (request == optionsRequest) options.setValue(UiState.success(data));
            }
            public void onError(ru.course.medklinik.data.remote.ApiError error) {
                if (request == optionsRequest) options.setValue(UiState.error(error));
            }
        });
    }
    public int diagnosisIndex(VisitOptions data) {
        for (int i = 0; i < data.diagnoses.size(); i++) if (Objects.equals(diagnosis, data.diagnoses.get(i).diagnosis_id)) return i + 1;
        return 0;
    }
    public int serviceIndex(VisitOptions data) {
        for (int i = 0; i < data.services.size(); i++) if (Objects.equals(service, data.services.get(i).service_id)) return i + 1;
        return 0;
    }
    public void finish(String recommendations, String result, Long diagnosis, Long service) {
        if (finishing || finished) return;
        if (result.trim().isEmpty()) {
            invalid("Введите результат");
            return;
        }
        this.recommendations = recommendations;
        summary = result;
        finishing = true;
        long request = generation;
        repository.visitFinish(appointment, complaints, examination, recommendations, result, diagnosis, service, new Callback<Boolean>() {
            public void onSuccess(Boolean ok) {
                if (request != generation) return;
                finishing = false;
                finished = true;
                emit("finished", null);
            }
            public void onError(ru.course.medklinik.data.remote.ApiError error) {
                if (request != generation) return;
                finishing = false;
                fail(error);
            }
        });
    }
}
