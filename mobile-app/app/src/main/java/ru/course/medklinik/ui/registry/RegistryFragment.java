package ru.course.medklinik.ui.registry;

import android.os.Bundle;
import android.app.AlertDialog;
import android.text.InputType;
import android.widget.EditText;
import android.widget.LinearLayout;

import ru.course.medklinik.model.Account;
import ru.course.medklinik.model.Appointment;
import ru.course.medklinik.model.RegistryData;
import ru.course.medklinik.ui.common.BaseFragment;
import ru.course.medklinik.ui.common.UiState;
import static ru.course.medklinik.ui.common.Formats.*;

public final class RegistryFragment extends BaseFragment {
    private void populate(LinearLayout cards, RegistryViewModel model) {
        cards.removeAllViews();
        UiState<RegistryData> state = model.state().getValue();
        if (state == null || state.data == null) return;
        int found = 0;
        for (Account patient : model.filtered()) {
            found++;
            LinearLayout c = card(cards);
            person(c, name(patient), patient.card_id == null ? "Карта не открыта" : "Карта № " + patient.card_number);
            if (patient.card_id != null) click(c, () -> new AlertDialog.Builder(requireContext()).setTitle(name(patient)).setItems(new String[]{"Запись на приём", "Оформить поступление"}, (dialog, selected) -> {
                if (selected == 0) go(() -> doctors(patient));
                else show(ru.course.medklinik.ui.hospital.HospitalFormFragment.admit(patient));
            }).show());
        }
        if (found == 0) note(cards, "Пациенты не найдены", "", SUBTLE, MUTED);
    }
    @Override protected void render() {
        RegistryViewModel model = vm(RegistryViewModel.class);
        screen("Регистратура", false, "calendar");
        refreshable(model);
        note(body, "Пациенты и записи", DATE.format(today()), SOFT, DEEP);
        LinearLayout quick = row();
        weight(quick, tile("Новый пациент", "Открыть карту", "user", SOFT, DEEP, () -> go(this::newPatient)));
        gap(quick, 10);
        weight(quick, tile("Стационар", "Пациенты отделения", "hospital", BLUE_BG, BLUE, () -> go(this::inpatients)));
        add(body, quick);
        heading(body, "Выберите пациента");
        EditText filter = field(body, "Фамилия или номер карты", model.query, InputType.TYPE_CLASS_TEXT, false);
        LinearLayout cards = column();
        add(body, cards);
        watch(filter, () -> { model.query = filter.getText().toString(); populate(cards, model); });
        bind(model.state(), d -> {
            populate(cards, model);
            if (!d.appointments.isEmpty()) {
                heading(body, "Ближайшие записи");
                for (Appointment x : d.appointments.subList(0, Math.min(d.appointments.size(), 5)))
                    note(body, name(x), stamp(x.planned_at) + " · " + status(x.status.wire), SUBTLE, INK);
            }
        }, model::load);
        model.load();
    }
}
