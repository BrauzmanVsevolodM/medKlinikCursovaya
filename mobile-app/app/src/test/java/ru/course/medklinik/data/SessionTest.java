package ru.course.medklinik.data;

import org.json.JSONObject;
import org.junit.Test;
import ru.course.medklinik.model.LoginResult;
import ru.course.medklinik.model.Role;
import static org.junit.Assert.*;

public class SessionTest {
    @Test public void clearRemovesTokenAccountRolesAndSelectedRole() throws Exception {
        Session session = new Session();
        session.login(LoginResult.fromJson(new JSONObject("{\"token\":\"token\",\"account\":{\"first_name\":\"Анна\",\"patient_id\":null},\"roles\":[{\"code\":\"DOCTOR\"}]}")));
        session.activeRole(Role.DOCTOR);
        assertTrue(session.isLoggedIn());
        assertFalse(session.patient());
        assertEquals(Role.DOCTOR, session.activeRole());
        session.clear();
        assertFalse(session.isLoggedIn());
        assertEquals("", session.token());
        assertNull(session.account());
        assertNull(session.activeRole());
        assertTrue(session.roles().isEmpty());
    }
    @Test(expected = IllegalArgumentException.class) public void roleOutsideAccountCannotBeSelected() {
        new Session().activeRole(Role.ADMIN);
    }
}
