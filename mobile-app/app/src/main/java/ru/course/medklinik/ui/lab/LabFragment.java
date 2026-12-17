package ru.course.medklinik.ui.lab;

import android.os.Bundle;
import android.app.AlertDialog;
import android.text.InputType;
import android.widget.LinearLayout;

import ru.course.medklinik.model.MedicalOrder;
import ru.course.medklinik.ui.common.BaseFragment;
import static ru.course.medklinik.ui.common.Formats.*;

public final class LabFragment extends BaseFragment {

    @Override protected void render() {
        LabViewModel model = vm(LabViewModel.class);
        screen("Назначения", false, "clipboard");
        refreshable(model);
        bind(model.state(), data -> {
            for (MedicalOrder order : data.pending) {
                LinearLayout c = card(body);
                label(c, order.name, 17, INK, true);
                label(c, "Карта № " + order.card_number, 13, MUTED, false);
                label(c, "Назначил врач: " + name(order), 13, MUTED, false);
                click(c, () -> show(ExecutionFragment.newInstance(order, data.work)));
            }
            if (data.pending.isEmpty()) empty("Ожидающих исследований нет", "");
        }, model::load);
        model.load();
    }
}
