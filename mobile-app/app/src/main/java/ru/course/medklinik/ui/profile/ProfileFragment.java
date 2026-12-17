package ru.course.medklinik.ui.profile;

import android.os.Bundle;
import android.app.AlertDialog;
import android.text.InputType;
import android.widget.EditText;
import android.widget.LinearLayout;

import ru.course.medklinik.ui.common.BaseFragment;
import static ru.course.medklinik.ui.common.Formats.*;

public final class ProfileFragment extends BaseFragment {

    @Override protected void render() {
        ProfileViewModel model = vm(ProfileViewModel.class);
        screen("Профиль", false, "user");
        events(model);
        bind(model.state(), a -> {
            LinearLayout c = card(body);
            person(c, name(a), "Личный кабинет пациента");
            space(c, 8);
            fact(c, "Дата рождения", a.birth_date);
            fact(c, "Карта", a.card_number);
            heading(body, "Контактные данные");
            EditText phone = field(body, "Телефон", model.phone, InputType.TYPE_CLASS_PHONE, false);
            EditText email = field(body, "Электронная почта", model.email, InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS, false);
            watch(phone, () -> model.phone = phone.getText().toString());
            watch(email, () -> model.email = email.getText().toString());
            action(body, "Сохранить изменения", 1, model::save);
            action(body, "Выйти из кабинета", 2, this::logout);
        }, model::load);
        model.load();
    }
}
