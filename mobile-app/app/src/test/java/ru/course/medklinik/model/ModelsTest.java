package ru.course.medklinik.model;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.ObjectInputStream;
import java.io.ObjectOutputStream;
import org.json.JSONObject;
import org.junit.Test;
import static org.junit.Assert.*;

public class ModelsTest {
    @Test public void appointmentReadsProtocolAndNulls() throws Exception {
        Appointment a = Appointment.fromJson(new JSONObject("{\"appointment_id\":42,\"status\":\"scheduled\",\"planned_at\":\"2026-12-17T09:00:00+03:00\",\"first_name\":\"Анна\",\"surname\":\"Иванова\",\"specialty\":null}"));
        assertEquals(Long.valueOf(42), a.appointment_id);
        assertEquals(AppointmentStatus.SCHEDULED, a.status);
        assertEquals("Анна Иванова", a.fullName());
        assertEquals("", a.specialty);
        assertNull(a.card_id);
        assertEquals(30, a.duration_minutes);
        assertEquals("2026-12-17T09:00:00+03:00", a.planned_at);
        Appointment changed = a.withStatus(AppointmentStatus.IN_PROGRESS);
        assertEquals(AppointmentStatus.SCHEDULED, a.status);
        assertEquals(AppointmentStatus.IN_PROGRESS, changed.status);
    }
    @Test public void doctorReadsFieldsAndDoesNotRetainMutableJson() throws Exception {
        JSONObject source = new JSONObject("{\"work_id\":7,\"first_name\":\"Анна\",\"surname\":\"Иванова\",\"specialty\":\"Терапевт\",\"building\":null,\"department\":\"Поликлиника\"}");
        Doctor d = Doctor.fromJson(source);
        source.put("first_name", "Другое имя");
        assertEquals(Long.valueOf(7), d.work_id);
        assertEquals("Анна Иванова", d.fullName());
        assertEquals("Терапевт", d.specialty);
        assertEquals("Поликлиника", d.department);
        assertEquals("", d.building);
        assertNull(Doctor.fromJson(new JSONObject()).work_id);
    }
    @Test public void medicalCardReadsAllergiesAndDiagnoses() throws Exception {
        MedicalCard card = MedicalCard.fromJson(new JSONObject("{\"card\":{\"blood_group\":\"II\",\"rh\":null},\"allergies\":[{\"name\":\"Пенициллин\",\"reaction\":null}],\"diagnoses\":[{\"icd_code\":\"J00\",\"name\":\"Ринит\"}]}"));
        assertEquals("II", card.blood_group);
        assertEquals("", card.rh);
        assertEquals(1, card.allergies.size());
        assertEquals("Пенициллин", card.allergies.get(0).name);
        assertEquals("", card.allergies.get(0).reaction);
        assertEquals("J00", card.diagnoses.get(0).icd_code);
        assertTrue(MedicalCard.fromJson(new JSONObject("{\"card\":null,\"allergies\":null}")).allergies.isEmpty());
        try {
            card.allergies.clear();
            fail("Список модели должен быть неизменяемым");
        }
        catch (UnsupportedOperationException expected) {
        }
    }
    @Test public void medicalOrderReadsResultAndNullFields() throws Exception {
        MedicalOrder order = MedicalOrder.fromJson(new JSONObject("{\"order_id\":8,\"name\":\"Анализ\",\"status\":\"has_results\",\"method\":null,\"conclusion\":\"Без отклонений\",\"completed_at\":\"2026-12-16T10:00:00Z\",\"reporter_surname\":null}"));
        assertEquals(Long.valueOf(8), order.order_id);
        assertEquals("Анализ", order.name);
        assertEquals("has_results", order.status);
        assertEquals("Без отклонений", order.conclusion);
        assertEquals("2026-12-16T10:00:00Z", order.completed_at);
        assertEquals("", order.method);
        assertEquals("", order.reporter_surname);
        MedicalOrder empty = MedicalOrder.fromJson(new JSONObject());
        assertNull(empty.order_id);
        assertEquals("", empty.result);
    }
    @Test public void modelsCanBeSerializedForFragmentArguments() throws Exception {
        MedicalCard card = MedicalCard.fromJson(new JSONObject("{\"allergies\":[{\"name\":\"Пыльца\"}]}"));
        ByteArrayOutputStream bytes = new ByteArrayOutputStream();
        try (ObjectOutputStream out = new ObjectOutputStream(bytes)) {
            out.writeObject(card);
        }
        try (ObjectInputStream in = new ObjectInputStream(new ByteArrayInputStream(bytes.toByteArray()))) {
            assertEquals("Пыльца", ((MedicalCard) in.readObject()).allergies.get(0).name);
        }
    }
}
