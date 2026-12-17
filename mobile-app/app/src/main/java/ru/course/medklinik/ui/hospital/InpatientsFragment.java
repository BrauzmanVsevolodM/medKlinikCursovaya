package ru.course.medklinik.ui.hospital;

import android.os.Bundle;
import android.app.AlertDialog;
import android.text.InputType;
import android.widget.EditText;
import android.widget.LinearLayout;
import java.util.List;
import ru.course.medklinik.model.Inpatient;
import ru.course.medklinik.ui.common.BaseFragment;
import ru.course.medklinik.ui.common.UiState;
import static ru.course.medklinik.ui.common.Formats.*;

public final class InpatientsFragment extends BaseFragment {
    private void populate(LinearLayout results, InpatientsViewModel model) {
        results.removeAllViews();
        UiState<List<Inpatient>> state = model.state().getValue();
        if (state == null || state.data == null) return;
        int shown = 0;
        for (Inpatient x : model.filtered()) {
            shown++;
            LinearLayout c = card(results);
            person(c, x.fullName(), "Палата " + x.number + " · " + x.department);
            space(c, 6);
            fact(c, "Лечащий врач", (x.doctor_first_name + " " + x.doctor_surname).trim());
            if (activeRole.equals("REGISTRAR") || activeRole.equals("DOCTOR")) click(c, () -> new AlertDialog.Builder(requireContext()).setTitle(x.fullName()).setItems(new String[]{"Перевод", "Выписка"}, (dialog, selected) -> show(HospitalFormFragment.newInstance(selected == 0 ? "transfer" : "discharge", x))).show());
        }
        if (shown == 0) note(results, "Активных госпитализаций нет", "", SUBTLE, MUTED);
    }
    @Override protected void render() {
        InpatientsViewModel model = vm(InpatientsViewModel.class);
        screen("Стационар", false, "hospital");
        refreshable(model);
        EditText filter = field(body, "Фамилия пациента или палата", model.query, InputType.TYPE_CLASS_TEXT, false);
        LinearLayout results = column();
        add(body, results);
        watch(filter, () -> { model.query = filter.getText().toString(); populate(results, model); });
        bind(model.state(), data -> populate(results, model), model::load);
        model.load();
    }
}
