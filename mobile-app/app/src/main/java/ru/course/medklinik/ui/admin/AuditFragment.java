package ru.course.medklinik.ui.admin;

import android.os.Bundle;
import android.app.AlertDialog;
import android.text.InputType;
import android.widget.LinearLayout;

import ru.course.medklinik.model.AuditEntry;
import ru.course.medklinik.model.RoleGrant;
import ru.course.medklinik.ui.common.BaseFragment;
import static ru.course.medklinik.ui.common.Formats.*;

public final class AuditFragment extends BaseFragment {
    @Override protected void render() {
        AuditViewModel model = vm(AuditViewModel.class);
        screen("Доступ и аудит", true, "");
        refreshable(model);
        bind(model.state(), data -> {
            heading(body, "Назначение ролей");
            for (RoleGrant x : data.roles) {
                LinearLayout c = card(body);
                person(c, x.login, x.name);
                space(c, 6);
                fact(c, "Назначил", x.fullName());
                fact(c, "Дата", stamp(x.granted_at));
                if (!x.revoked_at.isEmpty()) fact(c, "Отозвана", stamp(x.revoked_at));
            }
            heading(body, "Журнал действий");
            for (AuditEntry x : data.log) note(body, auditLabel(x), stamp(x.happened_at) + " · " + x.database_login, SUBTLE, INK);
            if (data.log.isEmpty()) empty("Операций пока нет", "");
        }, model::load);
        model.load();
    }
}
