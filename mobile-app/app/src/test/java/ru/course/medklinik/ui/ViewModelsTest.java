package ru.course.medklinik.ui;

import ru.course.medklinik.model.AppointmentStatus;
import androidx.arch.core.executor.testing.InstantTaskExecutorRule;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneId;
import java.util.Arrays;
import java.util.Collections;
import java.util.List;
import org.json.JSONObject;
import org.junit.Rule;
import org.junit.Test;
import ru.course.medklinik.data.remote.ApiError;
import ru.course.medklinik.data.repository.AppointmentRepository;
import ru.course.medklinik.data.repository.Callback;
import ru.course.medklinik.data.repository.DoctorRepository;
import ru.course.medklinik.data.repository.MedicalCardRepository;
import ru.course.medklinik.model.Account;
import ru.course.medklinik.model.Appointment;
import ru.course.medklinik.model.Doctor;
import ru.course.medklinik.model.MedicalOrder;
import ru.course.medklinik.model.Slot;
import ru.course.medklinik.ui.booking.BookingViewModel;
import ru.course.medklinik.ui.card.OrdersViewModel;
import ru.course.medklinik.ui.common.UiState;
import ru.course.medklinik.ui.doctor.VisitViewModel;
import ru.course.medklinik.ui.patient.AppointmentsViewModel;
import static org.junit.Assert.*;

public class ViewModelsTest {
    @Rule public InstantTaskExecutorRule executor = new InstantTaskExecutorRule();
    private final Clock clock = Clock.fixed(Instant.parse("2026-12-16T09:00:00Z"), ZoneId.of("Europe/Moscow"));
    private static Appointment appointment(long id, String date, String status) throws Exception {
        return Appointment.fromJson(new JSONObject().put("appointment_id", id).put("planned_at", date).put("status", status));
    }
    private static String errorOf(ru.course.medklinik.ui.common.Event<ru.course.medklinik.ui.common.Action> event) {
        ru.course.medklinik.ui.common.Action action = event.consume();
        assertEquals("error", action.target);
        return ((ApiError)action.data).message;
    }
    private static class FakeAppointments extends AppointmentRepository {
        List<Appointment> items = Collections.emptyList();
        int books;
        Callback<Appointment> pending;
        Callback<List<Slot>> slotsPending;
        FakeAppointments() {
            super(null);
        }
        @Override public void appointments(Callback<List<Appointment>> callback) {
            callback.onSuccess(items);
        }
        @Override public void slots(Doctor doctor, java.time.LocalDate day, Callback<List<Slot>> callback) {
            slotsPending = callback;
        }
        @Override public void book(Doctor doctor, Account card, Slot slot, Long reschedule, String reason, Callback<Appointment> callback) {
            books++;
            pending = callback;
        }
    }
    private static class FakeDoctor extends DoctorRepository {
        int finishes;
        int starts;
        Callback<Appointment> startPending;
        Callback<Boolean> pending;
        FakeDoctor() {
            super(null);
        }
        @Override public void visitStart(Appointment appointment, Callback<Appointment> callback) {
            starts++;
            startPending = callback;
        }
        @Override public void visitFinish(Appointment a, String complaints, String examination, String recommendations, String result, Long diagnosis, Long service, Callback<Boolean> callback) {
            finishes++;
            pending = callback;
        }
    }
    @Test public void appointmentsSplitUsesFixedInstantAndPreservesDisplayOrder() throws Exception {
        FakeAppointments repository = new FakeAppointments();
        Appointment future = appointment(1, "2026-12-16T13:00:00+03:00", "scheduled");
        Appointment past = appointment(2, "2026-12-16T11:00:00+03:00", "scheduled");
        Appointment boundary = appointment(3, "2026-12-16T12:00:00+03:00", "scheduled");
        Appointment cancelled = appointment(4, "2026-12-17T12:00:00+03:00", "cancelled");
        Appointment completed = appointment(5, "2026-12-17T12:00:00+03:00", "completed");
        Appointment invalid = appointment(6, "не дата", "scheduled");
        Appointment later = appointment(7, "2026-12-18T12:00:00+03:00", "scheduled");
        repository.items = Arrays.asList(later, completed, cancelled, boundary, past, invalid, future);
        AppointmentsViewModel model = new AppointmentsViewModel(repository, clock);
        model.load();
        assertEquals(UiState.Status.SUCCESS, model.state().getValue().status);
        assertEquals(Arrays.asList(future, later), model.state().getValue().data);
        model.past = true;
        model.load();
        assertEquals(Arrays.asList(completed, cancelled, boundary, past, invalid), model.state().getValue().data);
    }
    @Test public void continueIsAvailableOnlyWhenFreeSlotsAreLoaded() throws Exception {
        FakeAppointments repository = new FakeAppointments();
        BookingViewModel model = new BookingViewModel(repository, clock);
        Slot slot = Slot.fromJson(new JSONObject().put("starts_at", "2026-12-17T09:00:00Z"));
        assertFalse(model.canContinue());
        model.refreshSlots();
        assertFalse(model.canContinue());
        repository.slotsPending.onSuccess(Collections.singletonList(slot));
        assertTrue(model.canContinue());
        model.refreshSlots();
        repository.slotsPending.onSuccess(Collections.emptyList());
        assertFalse(model.canContinue());
        model.refreshSlots();
        repository.slotsPending.onSuccess(Collections.singletonList(slot));
        assertTrue(model.canContinue());
    }
    @Test public void switchingOrdersTabDropsPreviousListAndShowsEachOrderOnce() throws Exception {
        MedicalOrder active = MedicalOrder.fromJson(new JSONObject().put("order_id", 1).put("status", "ordered"));
        MedicalOrder done = MedicalOrder.fromJson(new JSONObject().put("order_id", 2).put("status", "has_results"));
        List<Callback<List<MedicalOrder>>> requests = new java.util.ArrayList<>();
        OrdersViewModel model = new OrdersViewModel(new MedicalCardRepository(null) {
            @Override public void orders(Callback<List<MedicalOrder>> callback) {
                requests.add(callback);
            }
        });
        model.load();
        requests.get(0).onSuccess(Arrays.asList(active, done));
        assertEquals(Collections.singletonList(active), model.state().getValue().data);
        model.choose(true);
        assertEquals(UiState.Status.LOADING, model.state().getValue().status);
        model.load();
        requests.get(1).onSuccess(Arrays.asList(active, done));
        assertEquals(Collections.singletonList(done), model.state().getValue().data);
    }
    @Test public void switchingAppointmentsTabDropsPreviousList() throws Exception {
        FakeAppointments repository = new FakeAppointments();
        Appointment future = appointment(1, "2026-12-17T12:00:00+03:00", "scheduled");
        Appointment completed = appointment(2, "2026-12-15T12:00:00+03:00", "completed");
        repository.items = Arrays.asList(future, completed);
        AppointmentsViewModel model = new AppointmentsViewModel(repository, clock);
        model.load();
        assertEquals(Collections.singletonList(future), model.state().getValue().data);
        model.choose(true);
        assertEquals(UiState.Status.LOADING, model.state().getValue().status);
        model.load();
        assertEquals(Collections.singletonList(completed), model.state().getValue().data);
    }
    @Test public void bookingWithoutSlotDoesNotSendRequest() throws Exception {
        FakeAppointments repository = new FakeAppointments();
        BookingViewModel model = new BookingViewModel(repository, clock);
        model.doctor = Doctor.fromJson(new JSONObject().put("work_id", 1));
        model.confirm("Причина");
        assertEquals(0, repository.books);
        assertNull(model.booking().getValue());
        assertEquals("Выберите свободное время", errorOf(model.events().getValue()));
    }
    @Test public void bookingIgnoresDoubleTapAndRepeatedTapAfterSuccess() throws Exception {
        FakeAppointments repository = new FakeAppointments();
        BookingViewModel model = new BookingViewModel(repository, clock);
        model.doctor = Doctor.fromJson(new JSONObject().put("work_id", 1));
        model.slot = Slot.fromJson(new JSONObject().put("starts_at", "2026-12-17T09:00:00Z"));
        model.confirm("Причина");
        model.confirm("Причина");
        assertEquals(1, repository.books);
        repository.pending.onSuccess(appointment(1, "2026-12-17T09:00:00Z", "scheduled"));
        model.confirm("Причина");
        assertEquals(1, repository.books);
    }
    @Test public void failedBookingCanBeRetriedAndOldScenarioCannotNavigate() throws Exception {
        FakeAppointments repository = new FakeAppointments();
        BookingViewModel model = new BookingViewModel(repository, clock);
        Doctor doctor = Doctor.fromJson(new JSONObject().put("work_id", 1));
        Slot slot = Slot.fromJson(new JSONObject().put("starts_at", "2026-12-17T09:00:00Z"));
        model.doctor = doctor;
        model.slot = slot;
        model.confirm("");
        repository.pending.onError(new ApiError(409, "Время занято"));
        assertEquals("Время занято", errorOf(model.events().getValue()));
        assertNull(model.booking().getValue());
        assertNull(model.slots().getValue());
        model.confirm("");
        assertEquals(2, repository.books);
        Callback<Appointment> old = repository.pending;
        model.begin(null, null);
        old.onSuccess(appointment(2, "2026-12-17T09:00:00Z", "scheduled"));
        assertNull(model.booking().getValue());
        assertNull(model.events().getValue());
    }
    @Test public void emptyVisitResultIsValidationErrorAndDoesNotSend() throws Exception {
        FakeDoctor repository = new FakeDoctor();
        VisitViewModel model = new VisitViewModel(repository);
        model.init(appointment(1, "2026-12-16T09:00:00Z", "in_progress"));
        model.finish("Рекомендации", "  \n ", null, null);
        assertEquals(0, repository.finishes);
        assertEquals("Введите результат", errorOf(model.events().getValue()));
        assertEquals(UiState.Status.SUCCESS, model.state().getValue().status);
    }
    @Test public void failedVisitOperationsKeepVisitOnScreenAndAllowRetry() throws Exception {
        FakeDoctor repository = new FakeDoctor();
        VisitViewModel model = new VisitViewModel(repository);
        model.init(appointment(1, "2026-12-16T09:00:00Z", "scheduled"));
        model.start();
        repository.startPending.onError(new ApiError(0, "Нет связи"));
        assertEquals("Нет связи", errorOf(model.events().getValue()));
        assertEquals(UiState.Status.SUCCESS, model.state().getValue().status);
        model.start();
        assertEquals(2, repository.starts);
        model.finish("", "Результат", null, null);
        repository.pending.onError(new ApiError(0, "Нет связи"));
        assertEquals(UiState.Status.SUCCESS, model.state().getValue().status);
        model.finish("", "Результат", null, null);
        assertEquals(2, repository.finishes);
    }
    @Test public void choosingAnotherDoctorStartsFromToday() throws Exception {
        BookingViewModel model = new BookingViewModel(new FakeAppointments(), clock);
        model.day = java.time.LocalDate.of(2026, 12, 20);
        model.chooseDoctor(Doctor.fromJson(new JSONObject().put("work_id", 1)));
        assertEquals(java.time.LocalDate.of(2026, 12, 16), model.day);
    }
    @Test public void finishingVisitIsProtectedAgainstDuplicateRequests() throws Exception {
        FakeDoctor repository = new FakeDoctor();
        VisitViewModel model = new VisitViewModel(repository);
        model.init(appointment(1, "2026-12-16T09:00:00Z", "in_progress"));
        model.finish("", "Результат", null, null);
        model.finish("", "Результат", null, null);
        assertEquals(1, repository.finishes);
        repository.pending.onSuccess(true);
        model.finish("", "Результат", null, null);
        assertEquals(1, repository.finishes);
    }
    @Test public void viewRecreationDoesNotResetPendingVisitStart() throws Exception {
        FakeDoctor repository = new FakeDoctor();
        VisitViewModel model = new VisitViewModel(repository);
        Appointment appointment = appointment(1, "2026-12-16T09:00:00Z", "scheduled");
        model.init(appointment);
        model.start();
        model.init(appointment);
        model.start();
        assertEquals(1, repository.starts);
        repository.startPending.onSuccess(appointment.withStatus(AppointmentStatus.IN_PROGRESS));
        assertEquals(AppointmentStatus.IN_PROGRESS, model.appointment.status);
    }
    @Test public void oldVisitResponseDoesNotChangeNewPatient() throws Exception {
        FakeDoctor repository = new FakeDoctor();
        VisitViewModel model = new VisitViewModel(repository);
        Appointment first = appointment(1, "2026-12-16T09:00:00Z", "scheduled");
        Appointment second = appointment(2, "2026-12-16T10:00:00Z", "scheduled");
        model.begin(first);
        model.start();
        model.begin(second);
        repository.startPending.onSuccess(first.withStatus(AppointmentStatus.IN_PROGRESS));
        assertSame(second, model.appointment);
        assertEquals(UiState.Status.SUCCESS, model.state().getValue().status);
    }
}
