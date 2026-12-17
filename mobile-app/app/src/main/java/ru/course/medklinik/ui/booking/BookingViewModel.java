package ru.course.medklinik.ui.booking;

import androidx.lifecycle.LiveData;
import androidx.lifecycle.MutableLiveData;
import java.time.Clock;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Locale;
import ru.course.medklinik.data.repository.AppointmentRepository;
import ru.course.medklinik.data.repository.Callback;
import ru.course.medklinik.model.Account;
import ru.course.medklinik.model.Appointment;
import ru.course.medklinik.model.Doctor;
import ru.course.medklinik.model.Slot;
import ru.course.medklinik.ui.common.Formats;
import ru.course.medklinik.ui.common.StateViewModel;
import ru.course.medklinik.ui.common.UiState;

public final class BookingViewModel extends StateViewModel<List<Doctor>> {
    private final AppointmentRepository repository;
    private final Clock clock;
    private final MutableLiveData<UiState<List<Slot>>> slots = new MutableLiveData<>();
    private final MutableLiveData<UiState<Appointment>> booking = new MutableLiveData<>();
    private List<Doctor> allDoctors = Collections.emptyList();
    public Doctor doctor;
    public Account card;
    public Long reschedule;
    public LocalDate day;
    public Slot slot;
    public String reason = "";
    public String query = "";
    private boolean booked;
    private long generation;
    private long slotRequest;
    public BookingViewModel(AppointmentRepository repository, Clock clock) {
        this.repository = repository;
        this.clock = clock;
        day = LocalDate.now(clock);
    }
    public LiveData<UiState<List<Slot>>> slots() {
        return slots;
    }
    public LiveData<UiState<Appointment>> booking() {
        return booking;
    }
    public void begin(Account card, Long reschedule) {
        generation++;
        slotRequest++;
        this.card = card;
        this.reschedule = reschedule;
        doctor = null;
        slot = null;
        reason = "";
        query = "";
        day = LocalDate.now(clock);
        booked = false;
        events.setValue(null);
        booking.setValue(null);
        slots.setValue(null);
    }
    public void load() {
        beginLoading();
        repository.doctors(callback(items -> {
            allDoctors = items;
            filter(query);
        }));
    }
    public void filter(String query) {
        this.query = query;
        List<Doctor> found = new ArrayList<>();
        String term = query.toLowerCase(Locale.forLanguageTag("ru-RU"));
        for (Doctor d : allDoctors) if ((d.fullName()+" "+d.specialty+" · "+d.department).toLowerCase(Locale.forLanguageTag("ru-RU")).contains(term)) found.add(d);
        state.setValue(UiState.success(Collections.unmodifiableList(found)));
    }
    public void chooseDoctor(Doctor doctor) {
        this.doctor = doctor;
        day = LocalDate.now(clock);
        slot = null;
        slots.setValue(null);
        emit("time", null);
    }
    public void loadSlots(LocalDate day) {
        loadSlots(day, false);
    }
    public void chooseDay(LocalDate day) {
        this.day = day;
        slot = null;
        slotRequest++;
        slots.setValue(null);
    }
    public void refreshSlots() {
        loadSlots(day, true);
    }
    private void loadSlots(LocalDate day, boolean preserveSelection) {
        this.day = day;
        if (!preserveSelection) slot = null;
        long request = ++slotRequest;
        slots.setValue(UiState.loading());
        repository.slots(doctor, day, new Callback<List<Slot>>() {
            public boolean forceRefresh() { return true; }
            public void onComplete() { finishRefresh(); }
            public void onSuccess(List<Slot> data) {
                if (request != slotRequest) return;
                if (slot != null) {
                    Slot previous = slot;
                    slot = null;
                    for (Slot available : data) if (available.starts_at.equals(previous.starts_at)) slot = available;
                }
                slots.setValue(UiState.success(data));
            }
            public void onError(ru.course.medklinik.data.remote.ApiError error) {
                if (request != slotRequest) return;
                if (error.status == 401) fail(error);
                else if (slots.getValue() != null && slots.getValue().status == UiState.Status.SUCCESS) emit("refreshError", error);
                else slots.setValue(UiState.error(error));
            }
        });
    }
    public List<Slot> group(List<Slot> data, boolean morning) {
        List<Slot> found = new ArrayList<>();
        for (Slot s : data) {
            try {
                if ((Formats.dateTime(s.starts_at).getHour() < 12) == morning) found.add(s);
            }
            catch (RuntimeException ignored) {
            }
        }
        return found;
    }
    public boolean canContinue() {
        UiState<List<Slot>> current = slots.getValue();
        return current != null && current.status == UiState.Status.SUCCESS && !current.data.isEmpty();
    }
    public void continueBooking() {
        if (slot == null) emit("toast", "Выберите свободное время");
        else emit("confirm", null);
    }
    public void confirm(String reason) {
        if (booked || (booking.getValue() != null && booking.getValue().status == UiState.Status.LOADING)) return;
        if (doctor == null || slot == null) {
            invalid("Выберите свободное время");
            return;
        }
        long request = generation;
        booking.setValue(UiState.loading());
        repository.book(doctor, card, slot, reschedule, reason, new Callback<Appointment>() {
            public void onSuccess(Appointment data) {
                if (request != generation) return;
                booked = true;
                booking.setValue(UiState.success(data));
                emit("ticket", data);
            }
            public void onError(ru.course.medklinik.data.remote.ApiError error) {
                if (request != generation) return;
                booking.setValue(null);
                slots.setValue(null);
                fail(error);
            }
        });
    }
}
