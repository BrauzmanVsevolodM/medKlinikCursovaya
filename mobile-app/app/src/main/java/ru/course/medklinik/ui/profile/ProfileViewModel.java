package ru.course.medklinik.ui.profile;

import ru.course.medklinik.model.Account;
import ru.course.medklinik.data.Session;
import ru.course.medklinik.data.repository.ProfileRepository;
import ru.course.medklinik.ui.common.FormViewModel;
import ru.course.medklinik.ui.common.UiState;

public final class ProfileViewModel extends FormViewModel<Account> {
    private final ProfileRepository repository;
    private final Session session;
    private boolean initialized;
    public String phone = "", email = "";
    public ProfileViewModel(ProfileRepository repository, Session session) {
        this.repository = repository;
        this.session = session;
    }
    @Override public void load() {
        beginLoading();
        repository.profile(callback(data -> {
            session.updateAccount(data);
            if (!initialized) {
                phone = data.phone;
                email = data.email;
                initialized = true;
            }
            state.setValue(UiState.success(data));
        }));
    }
    public void save() {
        if (!beginSubmit()) return;
        repository.contacts(phone.trim(), email.trim(), submitted(ok -> {
            emit("toast", "Контакты сохранены");
            load();
        }));
    }
}
