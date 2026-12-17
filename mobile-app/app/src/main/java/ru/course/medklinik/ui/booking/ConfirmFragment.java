package ru.course.medklinik.ui.booking;

import android.text.InputType;
import android.widget.EditText;
import android.widget.LinearLayout;
import ru.course.medklinik.ui.common.BaseFragment;
import static ru.course.medklinik.ui.common.Formats.*;

public final class ConfirmFragment extends BaseFragment {
    @Override protected void render() {
        BookingViewModel model = shared(BookingViewModel.class);
        events(model);
        if (model.doctor==null||model.slot==null) {
            back();
            return;
        }
        screen("Проверьте запись", true, "");
        label(body, "03 / 03  ПОДТВЕРЖДЕНИЕ", 12, BRAND, true);
        space(body, 12);
        LinearLayout c = card(body);
        person(c, name(model.doctor), model.doctor.specialty);
        space(c, 8);
        divider(c);
        space(c, 8);
        fact(c, "Дата и время", stamp(model.slot.starts_at));
        fact(c, "Продолжительность", "30 минут");
        fact(c, "Место", model.doctor.building+" · "+model.doctor.department);
        fact(c, "Пациент", name(model.card==null?account:model.card));
        EditText reason = field(body, "Причина обращения", model.reason, InputType.TYPE_CLASS_TEXT, true);
        watch(reason, ()->model.reason = val(reason));
        footer(model.reschedule==null?"Подтвердить запись":"Подтвердить перенос", ()->model.confirm(val(reason)));
        bind(model.booking(), r-> {
        }, null);
    }
}
