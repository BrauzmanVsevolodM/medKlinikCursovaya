package ru.course.medklinik.ui.registry;

import java.time.LocalDate;
import java.time.format.DateTimeFormatter;
import java.time.format.ResolverStyle;
import ru.course.medklinik.model.Account;
import ru.course.medklinik.data.repository.RegistryRepository;
import ru.course.medklinik.ui.common.FormViewModel;

public final class NewPatientViewModel extends FormViewModel<Account> {
    private final RegistryRepository repository;
    public String surname = "", given = "", patronymic = "", birth = "", phone = "", email = "";
    public int sex;
    public NewPatientViewModel(RegistryRepository repository) {
        this.repository = repository;
    }
    public void save() {
        LocalDate date;
        try {
            date = LocalDate.parse(birth.trim(), DateTimeFormatter.ofPattern("dd.MM.uuuu").withResolverStyle(ResolverStyle.STRICT));
        } catch (RuntimeException error) {
            invalid("Введите дату в формате ДД.ММ.ГГГГ");
            return;
        }
        if (surname.trim().isEmpty() || given.trim().isEmpty()) {
            invalid("Укажите фамилию и имя");
            return;
        }
        if (!beginSubmit()) return;
        repository.register(surname.trim(), given.trim(), patronymic.trim(), date.toString(), sex == 0 ? null : sex == 1 ? "male" : "female", phone.trim(), email.trim(), submitted(data -> emit("registered", data)));
    }
}
