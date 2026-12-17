package ru.course.medklinik.ui.auth;

import java.util.Set;
import ru.course.medklinik.data.Session;
import ru.course.medklinik.model.Role;
import ru.course.medklinik.ui.common.StateViewModel;
import ru.course.medklinik.ui.common.UiState;

public final class StaffRolesViewModel extends StateViewModel<Set<Role>> {
    private final Session session;
    public StaffRolesViewModel(Session session) {
        this.session = session;
        state.setValue(UiState.success(session.roles()));
    }
    public void select(Role role) {
        session.activeRole(role);
        emit("staff", null);
    }
}
