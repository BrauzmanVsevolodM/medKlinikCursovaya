package ru.course.medklinik.ui.card;

import android.widget.LinearLayout;
import ru.course.medklinik.model.HospitalStay;
import ru.course.medklinik.model.WardPlacement;
import ru.course.medklinik.ui.common.BaseFragment;
import static ru.course.medklinik.ui.common.Formats.*;

public final class HospitalHistoryFragment extends BaseFragment {
    @Override protected void render() {
        HospitalHistoryViewModel model = vm(HospitalHistoryViewModel.class);
        screen("Госпитализации", true, "");
        refreshable(model);
        bind(model.state(), data-> {
            if (data.isEmpty()) {
                empty("Госпитализаций пока нет", "");
                return;
            }
            LinearLayout section;
            for (HospitalStay x:data) {
                boolean active = x.discharged_at.isEmpty();
                section = card(body);
                label(section, active?"На лечении":"Выписан", 13, active?BRAND:MUTED, true);
                label(section, x.department, 17, INK, true);
                space(section, 5);
                fact(section, "Поступление", stamp(x.admitted_at));
                if (!active)fact(section, "Выписка", stamp(x.discharged_at));
                String doctor = (x.doctor_first_name+" "+x.doctor_surname).trim();
                if (!doctor.isEmpty())fact(section, "Лечащий врач", doctor);
                for (WardPlacement placement:x.placements) {
                    space(section, 5);
                    divider(section);
                    space(section, 5);
                    fact(section, "Палата "+placement.number, placement.building);
                    fact(section, "Начало размещения", stamp(placement.started_at));
                    if (!placement.ended_at.isEmpty())fact(section, "Окончание размещения", stamp(placement.ended_at));
                }
            }
        }, this::render);
        model.load();
    }
}
