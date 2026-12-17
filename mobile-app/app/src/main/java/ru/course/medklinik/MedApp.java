package ru.course.medklinik;

import androidx.lifecycle.ViewModel;
import androidx.lifecycle.ViewModelProvider;
import java.time.Clock;
import java.time.ZoneId;
import ru.course.medklinik.data.Session;
import ru.course.medklinik.data.remote.ClinicApi;
import ru.course.medklinik.data.repository.AppointmentRepository;
import ru.course.medklinik.data.repository.AuthRepository;
import ru.course.medklinik.data.repository.DoctorRepository;
import ru.course.medklinik.data.repository.AdminRepository;
import ru.course.medklinik.data.repository.HospitalRepository;
import ru.course.medklinik.data.repository.LabRepository;
import ru.course.medklinik.data.repository.MedicalCardRepository;
import ru.course.medklinik.data.repository.ProfileRepository;
import ru.course.medklinik.data.repository.RegistryRepository;
import ru.course.medklinik.data.cache.MemoryCache;
import ru.course.medklinik.ui.profile.ProfileViewModel;
import ru.course.medklinik.ui.registry.NewPatientViewModel;
import ru.course.medklinik.ui.registry.RegistryViewModel;
import ru.course.medklinik.ui.hospital.HospitalFormViewModel;
import ru.course.medklinik.ui.hospital.InpatientsViewModel;
import ru.course.medklinik.ui.admin.AuditViewModel;
import ru.course.medklinik.ui.admin.OrganizationViewModel;
import ru.course.medklinik.ui.lab.ExecutionViewModel;
import ru.course.medklinik.ui.lab.LabViewModel;
import ru.course.medklinik.ui.auth.LoginViewModel;
import ru.course.medklinik.ui.auth.StaffRolesViewModel;
import ru.course.medklinik.ui.booking.BookingViewModel;
import ru.course.medklinik.ui.booking.TicketViewModel;
import ru.course.medklinik.ui.card.HospitalHistoryViewModel;
import ru.course.medklinik.ui.card.MedicalCardViewModel;
import ru.course.medklinik.ui.card.OrdersViewModel;
import ru.course.medklinik.ui.doctor.DayViewModel;
import ru.course.medklinik.ui.doctor.VisitViewModel;

import ru.course.medklinik.ui.patient.AppointmentsViewModel;
import ru.course.medklinik.ui.patient.PatientHomeViewModel;

public final class MedApp extends android.app.Application {
    public final Session session = new Session();
    public ClinicApi api;
    public AuthRepository auth;
    public AppointmentRepository appointments;
    public MedicalCardRepository cards;
    public DoctorRepository doctors;
    public MemoryCache cache;
    public ProfileRepository profiles;
    public RegistryRepository registry;
    public HospitalRepository hospital;
    public AdminRepository admin;
    public LabRepository lab;
    public final Clock clock = Clock.system(ZoneId.of("Europe/Moscow"));
    @Override public void onCreate() {
        super.onCreate();
        api = new ClinicApi(this, session);
        cache = new MemoryCache(clock);
        session.onClear(cache::clear);
        auth = new AuthRepository(api, session, cache);
        appointments = new AppointmentRepository(api, cache);
        cards = new MedicalCardRepository(api, cache);
        doctors = new DoctorRepository(api, cache);
        profiles = new ProfileRepository(api, cache);
        registry = new RegistryRepository(api, cache);
        hospital = new HospitalRepository(api, cache);
        admin = new AdminRepository(api, cache);
        lab = new LabRepository(api, cache);
    }
    public final ViewModelProvider.Factory factory = new ViewModelProvider.Factory() {
        @Override public <T extends ViewModel> T create(Class<T> type) {
            ViewModel result;
            if (type == LoginViewModel.class) result = new LoginViewModel(auth, session);
            else if (type == StaffRolesViewModel.class) result = new StaffRolesViewModel(session);
            else if (type == PatientHomeViewModel.class) result = new PatientHomeViewModel(appointments, cards, clock);
            else if (type == AppointmentsViewModel.class) result = new AppointmentsViewModel(appointments, clock);
            else if (type == BookingViewModel.class) result = new BookingViewModel(appointments, clock);
            else if (type == TicketViewModel.class) result = new TicketViewModel(appointments, clock);
            else if (type == MedicalCardViewModel.class) result = new MedicalCardViewModel(cards);
            else if (type == OrdersViewModel.class) result = new OrdersViewModel(cards);
            else if (type == HospitalHistoryViewModel.class) result = new HospitalHistoryViewModel(cards);
            else if (type == DayViewModel.class) result = new DayViewModel(doctors, clock);
            else if (type == VisitViewModel.class) result = new VisitViewModel(doctors);
            else if (type == ProfileViewModel.class) result = new ProfileViewModel(profiles, session);
            else if (type == RegistryViewModel.class) result = new RegistryViewModel(registry);
            else if (type == NewPatientViewModel.class) result = new NewPatientViewModel(registry);
            else if (type == InpatientsViewModel.class) result = new InpatientsViewModel(hospital);
            else if (type == HospitalFormViewModel.class) result = new HospitalFormViewModel(hospital);
            else if (type == OrganizationViewModel.class) result = new OrganizationViewModel(admin);
            else if (type == AuditViewModel.class) result = new AuditViewModel(admin);
            else if (type == LabViewModel.class) result = new LabViewModel(lab);
            else if (type == ExecutionViewModel.class) result = new ExecutionViewModel(lab);
            else throw new IllegalArgumentException(type.getName());
            return type.cast(result);
        }
    };
}
