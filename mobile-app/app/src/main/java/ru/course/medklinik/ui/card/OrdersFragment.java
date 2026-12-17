package ru.course.medklinik.ui.card;

import android.os.Bundle;
import android.widget.LinearLayout;
import ru.course.medklinik.model.MedicalOrder;
import ru.course.medklinik.ui.common.BaseFragment;
import static ru.course.medklinik.ui.common.Formats.*;

public final class OrdersFragment extends BaseFragment {
    public static OrdersFragment newInstance(boolean finished) {
        OrdersFragment f = new OrdersFragment();
        Bundle b = new Bundle();
        b.putBoolean("finished", finished);
        f.setArguments(b);
        return f;
    }
    @Override protected void render() {
        OrdersViewModel model = vm(OrdersViewModel.class);
        if (model.state().getValue()==null)model.finished = getArguments()!=null&&getArguments().getBoolean("finished");
        screen("Мои назначения", true, "");
        refreshable(model);
        segment(body, new String[] {
            "Активные", "Выполненные"
        }, model.finished?1:0, i-> {
            model.choose(i==1);
            render();
        });
        bind(model.state(), items-> {
            int count = 0;
            for (MedicalOrder o:items) {
                boolean complete = model.finished;
                count++;
                LinearLayout c = card(body);
                label(c, status(o.status), 12, complete?BRAND:AMBER, true);
                space(c, 4);
                label(c, o.name, 17, INK, true);
                label(c, "Назначил врач: "+name(o)+" · "+stamp(o.ordered_at), 13, MUTED, false);
                if (!o.completed_at.isEmpty())action(c, "Открыть результат", 1, ()->go(()->result(o)));
            }
            if (count==0)empty(model.finished?"Выполненных назначений пока нет":"Активных назначений нет", "");
        }, this::render);
        model.load();
    }
}
