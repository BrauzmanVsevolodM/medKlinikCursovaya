package ru.course.medklinik.ui.auth;

import android.widget.LinearLayout;
import java.util.Set;
import ru.course.medklinik.model.Role;
import ru.course.medklinik.ui.common.BaseFragment;
import static ru.course.medklinik.ui.common.Formats.*;

public final class StaffRolesFragment extends BaseFragment {
    @Override protected void render() {
        StaffRolesViewModel model = vm(StaffRolesViewModel.class);
        events(model);
        Set<Role> available = app().session.roles();
        screen("Рабочий кабинет", hasBack(), "");
        LinearLayout c = card(body);
        person(c, name(account), "Сотрудник · учётная запись активна");
        heading(body, "Выберите рабочую роль");
        for (String role:new String[] {
            "DOCTOR", "REGISTRAR", "LAB", "ADMIN"
        })if (available.contains(Role.valueOf(role))) {
            String title = switch (role) {
                case "DOCTOR"->"Врач";
                case "REGISTRAR"->"Регистратура";
                case "LAB"->"Диагностика";
                default->"Администратор";
            };
            String detail = switch (role) {
                case "DOCTOR"->"Приёмы и медицинские записи";
                case "REGISTRAR"->"Записи и оформление пациентов";
                case "LAB"->"Назначения и результаты";
                default->"Структура и журнал действий";
            };
            LinearLayout option = card(body);
            person(option, title, detail);
            click(option, ()-> {
                model.select(Role.valueOf(role));
            });
        }
        action(body, "Выйти из учётной записи", 1, this::logout);
    }
}
