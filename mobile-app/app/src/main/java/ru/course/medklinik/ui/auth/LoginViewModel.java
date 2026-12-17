package ru.course.medklinik.ui.auth;

import ru.course.medklinik.data.Session;
import ru.course.medklinik.data.repository.AuthRepository;
import ru.course.medklinik.model.LoginResult;
import ru.course.medklinik.model.Role;
import ru.course.medklinik.ui.common.StateViewModel;
import ru.course.medklinik.ui.common.UiState;

public final class LoginViewModel extends StateViewModel<LoginResult> {
    private final AuthRepository repository;
    private final Session session;
    public boolean staffLogin;
    public LoginViewModel(AuthRepository repository, Session session) {
        this.repository = repository;
        this.session = session;
    }
    public void login(String login, String password, boolean patient, String preferred) {
        if (loading()) return;
        if (login.trim().isEmpty() || password.isEmpty()) {
            invalid("Введите логин и пароль");
            return;
        }
        state.setValue(UiState.loading());
        repository.login(login, password, operation(result -> {
            Role role = preferred == null ? null : Role.valueOf(preferred);
            if ((result.account.patient_id != null) != patient || (role != null && !result.roles.contains(role))) {
                repository.logout();
                state.setValue(null);
                invalid("Для этой учётной записи выбранный кабинет недоступен");
                return;
            }
            state.setValue(UiState.success(result));
            if (patient) emit("home", null);
            else if (role == null) emit("roles", null);
            else {
                session.activeRole(role);
                emit("staff", null);
            }
        }));
    }
    public String serverAddress() {
        return repository.serverAddress();
    }
    public boolean saveServerAddress(String address) {
        return repository.saveServerAddress(address);
    }
}
