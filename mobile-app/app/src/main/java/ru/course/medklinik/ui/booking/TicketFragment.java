package ru.course.medklinik.ui.booking;

import android.app.AlertDialog;
import android.os.Bundle;
import android.widget.EditText;
import android.widget.LinearLayout;
import ru.course.medklinik.model.Account;
import ru.course.medklinik.model.Appointment;
import ru.course.medklinik.ui.common.BaseFragment;
import static ru.course.medklinik.ui.common.Formats.*;

public final class TicketFragment extends BaseFragment {
    public static TicketFragment newInstance(Appointment appointment, Account card) {
        TicketFragment f = new TicketFragment();
        Bundle b = new Bundle();
        b.putSerializable("appointment", appointment);
        b.putSerializable("card", card);
        f.setArguments(b);
        return f;
    }
    @Override protected void render() {
        TicketViewModel model = vm(TicketViewModel.class);
        events(model);
        Appointment appointment = (Appointment)requireArguments().getSerializable("appointment");
        Account selectedCard = (Account)requireArguments().getSerializable("card");
        screen("Талон на приём", hasBack(), "");
        String current = appointment.status.wire;
        note(body, "scheduled".equals(current)?"Вы записаны":status(current), stamp(appointment.planned_at), SOFT, DEEP);
        LinearLayout c = card(body);
        person(c, name(appointment), appointment.specialty);
        space(c, 9);
        fact(c, "Подразделение", appointment.department);
        fact(c, "Корпус", appointment.building);
        fact(c, "Длительность", appointment.duration_minutes+" минут");
        fact(c, "Пациент", name(selectedCard==null?account:selectedCard));
        if ("scheduled".equals(current)) {
            note(body, "Приходите за 10 минут", "", BLUE_BG, BLUE);
            boolean future = model.future(appointment);
            if (future && patient())action(body, "Перенести запись", 1, ()->go(()->doctors(null, appointment.appointment_id)));
            if (future)action(body, "Отменить запись", 3, ()-> {
                EditText reason = new EditText(requireContext());
                reason.setHint("Причина отмены");
                AlertDialog dialog = new AlertDialog.Builder(requireContext()).setTitle("Отменить запись?").setView(reason).setNegativeButton("Назад", null).setPositiveButton("Отменить запись", null).create();
                dialog.setOnShowListener(x->dialog.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener(v-> {
                    if (val(reason).isEmpty()) {
                        reason.setError("Укажите причину");
                        return;
                    }
                    dialog.dismiss();
                    model.cancel(appointment, val(reason));
                }));
                dialog.show();
            });
        }
        footer(patient()?"К моим записям":"В регистратуру", ()->entry(patient()?()->appointments(false):this::registry));
        bind(model.state(), r-> {
        }, null);
    }
}
