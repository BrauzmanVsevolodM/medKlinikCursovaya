package ru.course.medklinik.ui.booking;

import android.text.InputType;
import android.widget.EditText;
import android.widget.LinearLayout;
import ru.course.medklinik.model.Doctor;
import ru.course.medklinik.ui.common.BaseFragment;
import static ru.course.medklinik.ui.common.Formats.*;

public final class DoctorsFragment extends BaseFragment {
    @Override protected void render() {
        BookingViewModel model = shared(BookingViewModel.class);
        events(model);
        screen("Запись к врачу", true, "");
        refreshable(model);
        label(body, "01 / 03  ВЫБОР ВРАЧА", 12, BRAND, true);
        space(body, 10);
        if (model.card!=null) {
            person(body, name(model.card), "Карта № "+model.card.card_number);
            space(body, 12);
        }
        EditText search = field(body, "Врач или специальность", model.query, InputType.TYPE_CLASS_TEXT, false);
        LinearLayout results = column();
        add(body, results);
        bind(model.state(), doctors-> {
            results.removeAllViews();
            for (Doctor d:doctors) {
                String detail = d.specialty+" · "+d.department;
                LinearLayout c = card(results);
                person(c, name(d), detail);
                space(c, 6);
                label(c, d.building, 13, MUTED, false);
                click(c, ()->model.chooseDoctor(d));
            }
            if (doctors.isEmpty())note(results, "Врачи не найдены", "", SUBTLE, MUTED);
        }, this::render);
        model.load();
        watch(search, ()->model.filter(val(search)));
    }
}
