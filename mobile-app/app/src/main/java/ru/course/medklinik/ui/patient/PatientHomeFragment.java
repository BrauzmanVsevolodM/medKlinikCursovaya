package ru.course.medklinik.ui.patient;

import android.widget.LinearLayout;
import ru.course.medklinik.ui.common.BaseFragment;
import static ru.course.medklinik.ui.common.Formats.*;

public final class PatientHomeFragment extends BaseFragment {
    @Override protected void render() {
        PatientHomeViewModel model = vm(PatientHomeViewModel.class);
        screen("", false, "home");
        refreshable(model);
        body.setPadding(0, 0, 0, dp(20));
        LinearLayout hero = column();
        hero.setBackgroundColor(DEEP);
        pad(hero, 20, 22);
        label(hero, "МОЯ МЕДИЦИНА", 11, SOFT, true);
        space(hero, 12);
        label(hero, "Добрый день,\n"+account.first_name, 28, CANVAS, true);
        space(hero, 7);
        label(hero, longToday(), 13, SOFT, false);
        add(body, hero);
        LinearLayout main = column();
        pad(main, 20, 14);
        add(body, main);
        LinearLayout visit = column();
        add(main, visit);
        action(main, "Записаться к врачу", 0, ()->go(()->doctors(null)));
        LinearLayout quick = row();
        weight(quick, tile("Медкарта", "История здоровья", "file", BLUE_BG, BLUE, ()->entry(this::medicalCard)));
        gap(quick, 10);
        weight(quick, tile("Назначения", "Результаты и статус", "clipboard", AMBER_BG, AMBER, ()->go(()->orders(false))));
        add(main, quick);
        space(main, 12);
        LinearLayout results = column();
        add(main, results);
        observe(model.state(), next-> {
            visit.removeAllViews();
            if (next!=null) {
                LinearLayout c = card(visit);
                label(c, stamp(next.planned_at), 13, BLUE, true);
                space(c, 6);
                person(c, name(next), next.department);
                click(c, ()->go(()->ticket(next, null)));
            }
        }, error -> note(visit, error.message, "", RED_BG, RED));
        observe(model.result(), item-> {
            results.removeAllViews();
            if (item!=null) {
                LinearLayout c = card(results);
                person(c, "Готов результат", item.name);
                click(c, ()->go(()->result(item)));
            }
        }, error -> {
        });
        model.load();
    }
}
