package ru.course.medklinik.ui.common;

import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.time.ZoneId;
import java.time.ZonedDateTime;
import java.time.format.DateTimeFormatter;
import java.util.Locale;
import ru.course.medklinik.model.AuditEntry;

public final class Formats {
    private Formats() {
    }
    public static String longToday() {
        return DateTimeFormatter.ofPattern("EEEE, d MMMM", RU).format(today());
    }
    public static final ZoneId MOSCOW = ZoneId.of("Europe/Moscow");
    public static final Locale RU = Locale.forLanguageTag("ru-RU");
    public static final DateTimeFormatter DATE = DateTimeFormatter.ofPattern("d MMMM", RU), TIME = DateTimeFormatter.ofPattern("HH:mm", RU);
    public static String initials(String value) {
        StringBuilder s = new StringBuilder();
        for (String p:value.split(" +")) {
            if (!p.isEmpty()&&s.length()<2)s.append(p.charAt(0));
        }
        return s.toString().toUpperCase(RU);
    }
    public static LocalDate today() {
        return LocalDate.now(MOSCOW);
    }
    public static ZonedDateTime dateTime(String raw) {
        return OffsetDateTime.parse(raw).atZoneSameInstant(MOSCOW);
    }
    public static String stamp(String raw) {
        try {
            var d = dateTime(raw);
            return DATE.format(d)+" · "+TIME.format(d);
        }
        catch (Exception e) {
            return raw.isEmpty()?"—":raw;
        }
    }
    public static String clock(String raw) {
        try {
            return TIME.format(dateTime(raw));
        }
        catch (Exception e) {
            return "—";
        }
    }
    public static String auditLabel(AuditEntry item) {
        switch (item.table_name) {
            case "appointment": return item.operation.equals("INSERT") ? "Запись на приём создана" : "Приём изменён";
            case "patient_diagnosis": return "Диагноз сохранён";
            case "medical_order": return "Назначение сохранено";
            case "order_execution": return "Выполнение исследования";
            case "hospitalization": return "Госпитализация";
            case "placement": return "Размещение пациента";
            default: return "Доступ пользователя";
        }
    }
    public static String status(String s) {
        return switch (s) {
            case "scheduled"->"Запланирован";
            case "completed"->"Завершён";
            case "has_results"->"Результат готов";
            case "cancelled"->"Отменён";
            case "no_show"->"Неявка";
            case "in_progress"->"В работе";
            default->"Ожидает";
        };
    }
}
