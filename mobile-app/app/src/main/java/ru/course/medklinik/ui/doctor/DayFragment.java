package ru.course.medklinik.ui.doctor;

import android.widget.LinearLayout;
import ru.course.medklinik.model.Appointment;
import ru.course.medklinik.model.AppointmentStatus;
import ru.course.medklinik.ui.common.BaseFragment;
import static ru.course.medklinik.ui.common.Formats.*;

public final class DayFragment extends BaseFragment {
    @Override protected void render() {
        DayViewModel model = shared(DayViewModel.class);
        screen("Рабочий день", false, "calendar");
        refreshable(model);
        person(body, name(account), "Врач");
        datePicker(body, model.date, d-> {
            model.date = d;
            render();
        });
        bind(model.state(), data-> {
            int completed = model.count(data, AppointmentStatus.COMPLETED), waiting = model.count(data, AppointmentStatus.SCHEDULED);
            LinearLayout totals = row();
            weight(totals, metric(""+data.size(), "Приёмов", BLUE_BG, BLUE));
            gap(totals, 7);
            weight(totals, metric(""+completed, "Завершено", SOFT, DEEP));
            gap(totals, 7);
            weight(totals, metric(""+waiting, "Ожидают", AMBER_BG, AMBER));
            add(body, totals);
            heading(body, "Приёмы");
            for (Appointment a:data) {
                LinearLayout c = card(body);
                label(c, clock(a.planned_at)+" · "+name(a), 16, INK, true);
                label(c, status(a.status.wire)+" · "+a.department, 13, MUTED, false);
                click(c, ()->go(()->visit(a)));
            }
            if (data.size()==0)empty("Приёмов на эту дату нет", "");
        }, this::render);
        model.load();
    }
}
