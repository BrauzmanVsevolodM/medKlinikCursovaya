package ru.course.medklinik.ui.admin;

import android.os.Bundle;
import android.app.AlertDialog;
import android.text.InputType;
import android.widget.LinearLayout;

import ru.course.medklinik.model.Department;
import java.util.Map;
import java.util.List;
import ru.course.medklinik.model.StaffMember;
import ru.course.medklinik.ui.common.BaseFragment;
import static ru.course.medklinik.ui.common.Formats.*;

public final class OrganizationFragment extends BaseFragment {
    public static OrganizationFragment newInstance(boolean employees) {
        OrganizationFragment fragment = new OrganizationFragment();
        Bundle args = new Bundle();
        args.putBoolean("employees", employees);
        fragment.setArguments(args);
        return fragment;
    }
    @Override protected void render() {
        OrganizationViewModel model = vm(OrganizationViewModel.class);
        if (model.state().getValue() == null) model.employees = requireArguments().getBoolean("employees");
        screen("Организация", false, "calendar");
        refreshable(model);
        bind(model.state(), data -> {
            LinearLayout hero = card(body, DEEP);
            label(hero, data.organization.name, 23, CANVAS, true);
            label(hero, data.organization.phone, 13, SOFT, false);
            segment(body, new String[]{"Корпуса", "Сотрудники"}, model.employees ? 1 : 0, index -> {
                model.employees = index == 1;
                render();
            });
            if (model.employees) {
                for (StaffMember x : data.staff) note(body, x.fullName(), x.position + " · " + x.department, SUBTLE, INK);
            } else {
                for (Map.Entry<String, List<Department>> group : model.departments(data).entrySet()) {
                    if (!group.getKey().isEmpty()) heading(body, group.getKey());
                    for (Department department : group.getValue()) {
                        note(body, department.name, department.wards != null && department.wards > 0 ? "Палат: " + department.wards : "", SUBTLE, INK);
                    }
                }
            }
        }, model::load);
        footer("Учётные записи и доступ", () -> go(this::audit));
        model.load();
    }
}
