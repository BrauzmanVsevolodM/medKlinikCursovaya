package ru.course.medklinik.ui.card;

import android.widget.LinearLayout;
import java.util.List;
import ru.course.medklinik.model.Allergy;
import ru.course.medklinik.model.Diagnosis;
import ru.course.medklinik.ui.common.BaseFragment;
import static ru.course.medklinik.ui.common.Formats.*;

public final class MedicalCardFragment extends BaseFragment {
    @Override protected void render() {
        MedicalCardViewModel model = vm(MedicalCardViewModel.class);
        screen("Медицинская карта", false, "file");
        refreshable(model);
        LinearLayout patient = card(body);
        person(patient, name(account), "Карта № "+account.card_number);
        bind(model.state(), c-> {
            LinearLayout values = row();
            weight(values, metric(c.blood_group, "Группа крови", BLUE_BG, BLUE));
            gap(values, 10);
            String rh = c.rh;
            weight(values, metric(rh.isEmpty()?"—":rh.equals("positive")?"Rh+":"Rh−", "Резус-фактор", SOFT, DEEP));
            add(body, values);
            space(body, 12);
            for (Allergy a:c.allergies) {
                note(body, "Аллергия: "+a.name, a.reaction, RED_BG, RED);
            }
            segment(body, new String[] {
                "Диагнозы", "Результаты", "История"
            }, 0, i-> {
                if (i==1)go(()->orders(true));
                if (i==2)go(this::hospitalHistory);
            });
            heading(body, "Последние диагнозы");
            List<Diagnosis> diagnoses = c.diagnoses;
            for (Diagnosis x:diagnoses) {
                LinearLayout item = card(body);
                label(item, x.icd_code+" · "+x.name, 15, INK, true);
                label(item, stamp(x.recorded_at)+" · "+name(x), 13, MUTED, false);
            }
            if (diagnoses.isEmpty())empty("Диагнозов пока нет", "");
            action(body, "Госпитализации", 1, ()->go(this::hospitalHistory));
        }, this::render);
        model.load();
    }
}
