package ru.course.medklinik.ui.patient;

import android.os.Bundle;
import android.widget.LinearLayout;
import ru.course.medklinik.model.Appointment;
import ru.course.medklinik.ui.common.BaseFragment;
import static ru.course.medklinik.ui.common.Formats.*;

public final class AppointmentsFragment extends BaseFragment {
    public static AppointmentsFragment newInstance(boolean past) {
        AppointmentsFragment f = new AppointmentsFragment();
        Bundle b = new Bundle();
        b.putBoolean("past", past);
        f.setArguments(b);
        return f;
    }
    @Override protected void render() {
        AppointmentsViewModel model = vm(AppointmentsViewModel.class);
        if (model.state().getValue() == null) model.past = getArguments() != null && getArguments().getBoolean("past");
        screen("Мои записи", false, "calendar");
        refreshable(model);
        segment(body, new String[] {
            "Предстоящие", "История"
        }, model.past?1:0, i-> {
            model.choose(i==1);
            render();
        });
        bind(model.state(), data-> {
            int shown = 0;
            for (Appointment a:data) {
                shown++;
                LinearLayout c = card(body);
                label(c, stamp(a.planned_at), 15, BLUE, true);
                space(c, 6);
                person(c, name(a), a.department);
                space(c, 5);
                label(c, status(a.status.wire), 12, BRAND, true);
                click(c, ()->go(()->ticket(a, null)));
            }
            if (shown==0)empty("Записей пока нет", model.past?"Здесь появятся прошедшие приёмы":"Выберите врача и удобное время");
        }, this::render);
        model.load();
        footer("Новая запись", ()->go(()->doctors(null)));
    }
}
