package ru.course.medklinik.ui;

import org.junit.Test;
import ru.course.medklinik.ui.common.Event;
import static org.junit.Assert.*;

public class EventTest {
    @Test public void eventCanBeConsumedOnlyOnce() {
        Event<String> event = new Event<>("Открыть талон");
        assertEquals("Открыть талон", event.consume());
        assertNull(event.consume());
    }
}
