package ru.course.medklinik.ui.lab;

import android.os.Bundle;
import android.app.AlertDialog;
import android.text.InputType;
import android.widget.LinearLayout;
import android.widget.Spinner;
import java.util.ArrayList;
import java.util.List;
import ru.course.medklinik.model.LabWork;
import ru.course.medklinik.model.MedicalOrder;
import ru.course.medklinik.ui.common.BaseFragment;
import static ru.course.medklinik.ui.common.Formats.*;

public final class ExecutionFragment extends BaseFragment {
    public static ExecutionFragment newInstance(MedicalOrder order, List<LabWork> work) {
        ExecutionFragment fragment = new ExecutionFragment();
        Bundle args = new Bundle();
        args.putSerializable("order", order);
        args.putSerializable("work", new ArrayList<>(work));
        fragment.setArguments(args);
        return fragment;
    }
    @Override protected void render() {
        ExecutionViewModel model = vm(ExecutionViewModel.class);
        MedicalOrder order = (MedicalOrder) requireArguments().getSerializable("order");
        @SuppressWarnings("unchecked") List<LabWork> work = (List<LabWork>) requireArguments().getSerializable("work");
        screen("Выполнение назначения", true, "");
        events(model);
        LinearLayout c = card(body);
        label(c, "НАЗНАЧЕНИЕ № " + order.order_id, 12, BLUE, true);
        space(c, 5);
        label(c, order.name, 20, INK, true);
        space(c, 8);
        fact(c, "Карта", order.card_number);
        fact(c, "Назначил врач", name(order));
        heading(body, "Исполнитель");
        person(body, name(account), "Результат сохраняется от вашего имени");
        space(body, 10);
        Spinner department = choice("Подразделение", work, x -> x.department, false);
        department.setSelection(model.department);
        pick(department, () -> model.department = department.getSelectedItemPosition());
        draftField("Метод", model.method, InputType.TYPE_CLASS_TEXT, false, value -> model.method = value);
        draftField("Заключение", model.conclusion, InputType.TYPE_CLASS_TEXT, true, value -> model.conclusion = value);
        footer("Завершить выполнение", () -> model.save(order.order_id, work.isEmpty() ? null : work.get(model.department).work_id));
    }
}
