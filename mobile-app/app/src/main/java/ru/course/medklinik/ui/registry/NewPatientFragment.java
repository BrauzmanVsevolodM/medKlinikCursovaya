package ru.course.medklinik.ui.registry;

import android.os.Bundle;
import android.app.AlertDialog;
import android.text.InputType;
import android.widget.EditText;
import android.widget.Spinner;
import java.util.Arrays;

import ru.course.medklinik.ui.common.BaseFragment;
import static ru.course.medklinik.ui.common.Formats.*;

public final class NewPatientFragment extends BaseFragment {
    private EditText birthField, surnameField;
    @Override protected boolean validation(ru.course.medklinik.data.remote.ApiError error) {
        EditText field = error.message.equals("Введите дату в формате ДД.ММ.ГГГГ") ? birthField
            : error.message.equals("Укажите фамилию и имя") ? surnameField : null;
        if (field == null) return false;
        field.requestFocus();
        field.setError(error.message);
        return true;
    }
    @Override public void onDestroyView() {
        birthField = null;
        surnameField = null;
        super.onDestroyView();
    }

    @Override protected void render() {
        NewPatientViewModel model = vm(NewPatientViewModel.class);
        screen("Новый пациент", true, "");
        events(model);
        heading(body, "Личные данные");
        surnameField = draftField("Фамилия", model.surname, InputType.TYPE_CLASS_TEXT, false, value -> model.surname = value);
        draftField("Имя", model.given, InputType.TYPE_CLASS_TEXT, false, value -> model.given = value);
        draftField("Отчество", model.patronymic, InputType.TYPE_CLASS_TEXT, false, value -> model.patronymic = value);
        EditText birth = draftField("Дата рождения", model.birth, InputType.TYPE_CLASS_DATETIME | InputType.TYPE_DATETIME_VARIATION_DATE, false, value -> model.birth = value);
        birthField = birth;
        birth.setHint("ДД.ММ.ГГГГ");
        Spinner sex = choice("Пол", Arrays.asList("Мужской", "Женский"), x -> x, true);
        sex.setSelection(model.sex);
        pick(sex, () -> model.sex = sex.getSelectedItemPosition());
        heading(body, "Контакты");
        draftField("Телефон", model.phone, InputType.TYPE_CLASS_PHONE, false, value -> model.phone = value);
        draftField("Электронная почта", model.email, InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS, false, value -> model.email = value);
        footer("Сохранить пациента", model::save);
    }
}
