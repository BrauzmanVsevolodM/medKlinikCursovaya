package ru.course.medklinik.ui.card;

import android.os.Bundle;
import android.widget.LinearLayout;
import ru.course.medklinik.model.MedicalOrder;
import ru.course.medklinik.ui.common.BaseFragment;
import static ru.course.medklinik.ui.common.Formats.*;

public final class ResultFragment extends BaseFragment {
    public static ResultFragment newInstance(MedicalOrder order) {
        ResultFragment f = new ResultFragment();
        Bundle b = new Bundle();
        b.putSerializable("order", order);
        f.setArguments(b);
        return f;
    }
    @Override protected void render() {
        MedicalOrder o = (MedicalOrder)requireArguments().getSerializable("order");
        screen("Результат исследования", true, "");
        person(body, o.name, stamp(o.completed_at));
        space(body, 14);
        note(body, "Результат готов", "", SOFT, BRAND);
        LinearLayout c = card(body);
        if (!o.method.isEmpty())fact(c, "Метод", o.method);
        if (!o.department.isEmpty())fact(c, "Подразделение", o.department);
        String reporter = (o.reporter_first_name+" "+o.reporter_surname).trim();
        if (!reporter.isEmpty())fact(c, "Описал результат", reporter);
        heading(body, "Заключение");
        label(body, o.conclusion.isEmpty()?o.result:o.conclusion, 16, INK, false);
        footer("К медицинской карте", ()->entry(this::medicalCard));
    }
}
