package ru.course.medklinik.ui.hospital;

import android.os.Bundle;
import android.app.AlertDialog;
import android.text.InputType;
import android.widget.Spinner;
import java.util.Arrays;
import ru.course.medklinik.model.Account;
import ru.course.medklinik.model.Inpatient;
import ru.course.medklinik.ui.common.BaseFragment;
import static ru.course.medklinik.ui.common.Formats.*;

public final class HospitalFormFragment extends BaseFragment {
    public static HospitalFormFragment admit(Account patient) {
        HospitalFormFragment fragment = new HospitalFormFragment();
        Bundle args = new Bundle();
        args.putString("mode", "admit");
        args.putSerializable("patient", patient);
        fragment.setArguments(args);
        return fragment;
    }
    public static HospitalFormFragment newInstance(String mode, Inpatient selected) {
        HospitalFormFragment fragment = new HospitalFormFragment();
        Bundle args = new Bundle();
        args.putString("mode", mode);
        args.putSerializable("selected", selected);
        fragment.setArguments(args);
        return fragment;
    }
    @Override protected void render() {
        HospitalFormViewModel model = vm(HospitalFormViewModel.class);
        String mode = requireArguments().getString("mode");
        Account patient = (Account) requireArguments().getSerializable("patient");
        Inpatient selected = (Inpatient) requireArguments().getSerializable("selected");
        Long card = patient == null ? null : patient.card_id;
        Long hospitalization = selected == null ? null : selected.hospitalization_id;
        screen("Госпитализация", true, "");
        events(model);
        person(body, patient != null ? name(patient) : selected.fullName(), "Карта № " + (patient != null ? patient.card_number : selected.card_number));
        space(body, 12);
        heading(body, mode.equals("admit") ? "Поступление" : mode.equals("transfer") ? "Перевод" : "Выписка");
        if (mode.equals("discharge")) {
            Spinner outcome = choice("Исход", Arrays.asList("Улучшение", "Выздоровление", "Без изменений"), x -> x, false);
            outcome.setSelection(model.outcome);
            pick(outcome, () -> model.outcome = outcome.getSelectedItemPosition());
            draftField("Рекомендации", model.recommendations, InputType.TYPE_CLASS_TEXT, true, value -> model.recommendations = value);
            footer("Оформить выписку", () -> confirmAction("Подтвердить выписку?", () -> model.save(mode, card, hospitalization, null, null)));
            return;
        }
        if (mode.equals("transfer")) note(body, "Текущая палата " + selected.number, selected.department, SOFT, DEEP);
        bind(model.state(), wards -> {
            Spinner ward = choice(mode.equals("transfer") ? "Новая палата" : "Палата", wards, x -> x.number + " · " + x.department, false);
            ward.setSelection(model.wardIndex(wards));
            model.wardId = wards.isEmpty() ? null : wards.get(model.wardIndex(wards)).ward_id;
            pick(ward, () -> {
                int index = ward.getSelectedItemPosition();
                model.wardId = index >= 0 && index < wards.size() ? wards.get(index).ward_id : null;
            });
            Spinner doctor = choice("Лечащий врач", model.doctors, x -> x.fullName() + " · " + x.department, true);
            doctor.setSelection(model.doctorIndex());
            pick(doctor, () -> {
                int index = doctor.getSelectedItemPosition() - 1;
                model.doctorId = index >= 0 && index < model.doctors.size() ? model.doctors.get(index).work_id : null;
            });
            if (mode.equals("admit")) draftField("Основание госпитализации", model.reason, InputType.TYPE_CLASS_TEXT, true, value -> model.reason = value);
        }, model::load);
        footer(mode.equals("admit") ? "Оформить поступление" : "Оформить перевод", () -> {
            model.save(mode, card, hospitalization, model.wardId, model.doctorId);
        });
        model.load();
    }
}
