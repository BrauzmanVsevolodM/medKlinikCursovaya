package ru.course.medklinik.ui.doctor;

import android.os.Bundle;
import android.text.InputType;
import android.widget.EditText;
import android.widget.LinearLayout;
import ru.course.medklinik.model.Appointment;
import ru.course.medklinik.model.AppointmentStatus;
import ru.course.medklinik.ui.common.BaseFragment;
import static ru.course.medklinik.ui.common.Formats.*;

public final class VisitFragment extends BaseFragment {
    public static VisitFragment newInstance(Appointment appointment) {
        VisitFragment f = new VisitFragment();
        Bundle b = new Bundle();
        b.putSerializable("appointment", appointment);
        f.setArguments(b);
        return f;
    }
    @Override protected void render() {
        VisitViewModel model = shared(VisitViewModel.class);
        events(model);
        screen("Приём пациента", true, "");
        model.init((Appointment)requireArguments().getSerializable("appointment"));
        bind(model.state(), a-> {
            body.removeAllViews();
            removeFooter();
            LinearLayout c = card(body);
            person(c, name(a), "Карта № "+a.card_number);
            space(c, 7);
            fact(c, "Время", stamp(a.planned_at));
            fact(c, "Статус", status(a.status.wire));
            if (a.status==AppointmentStatus.SCHEDULED)footer("Начать приём", model::start);
            if (a.status!=AppointmentStatus.IN_PROGRESS)return;
            heading(body, "Осмотр");
            EditText complaints = field(body, "Жалобы", model.complaints, InputType.TYPE_CLASS_TEXT, true);
            EditText examination = field(body, "Объективный осмотр", model.examination, InputType.TYPE_CLASS_TEXT, true);
            watch(complaints, ()->model.complaints = val(complaints));
            watch(examination, ()->model.examination = val(examination));
            footer("Перейти к заключению", ()->model.conclude(val(complaints), val(examination)));
        }, null);
    }
}
