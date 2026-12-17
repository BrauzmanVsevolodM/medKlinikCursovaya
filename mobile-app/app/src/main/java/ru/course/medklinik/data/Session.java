package ru.course.medklinik.data;

import java.util.Collections;
import java.util.Set;
import ru.course.medklinik.model.Account;
import ru.course.medklinik.model.LoginResult;
import ru.course.medklinik.model.Role;

public final class Session {
    private Runnable onClear = () -> { };
    public void onClear(Runnable action) { onClear = action; }
    private volatile String token = "";
    private Account account;
    private Set<Role> roles = Collections.emptySet();
    private Role activeRole;
    public String token() {
        return token;
    }
    public Account account() {
        return account;
    }
    public Set<Role> roles() {
        return roles;
    }
    public Role activeRole() {
        return activeRole;
    }
    public void activeRole(Role role) {
        if (!roles.contains(role)) throw new IllegalArgumentException("Роль недоступна");
        activeRole = role;
    }
    public void login(LoginResult result) {
        token = result.token;
        account = result.account;
        roles = result.roles;
    }
    public void updateAccount(Account value) {
        account = value;
    }
    public boolean isLoggedIn() {
        return !token.isEmpty();
    }
    public boolean patient() {
        return account != null && account.patient_id != null;
    }
    public void clear() {
        onClear.run();
        token = "";
        account = null;
        roles = Collections.emptySet();
        activeRole = null;
    }
}
