package ru.course.medklinik.data.cache;

public final class CachePolicy {
    public static final long SESSION = Long.MAX_VALUE;
    public static final long PROFILE = 10 * 60_000L;
    public static final long PATIENT = 2 * 60_000L;
    public static final long WORK = 30_000L;
    public static final long ALWAYS = 0;
    private CachePolicy() { }
    public static long maxAge(String route) {
        switch (route) {
            case "doctors": case "visit-options": case "organization": return SESSION;
            case "card": case "hospital-history": case "profile": return PROFILE;
            case "appointments": case "orders": return PATIENT;
            case "day": case "registry": case "inpatients": case "wards":
            case "hospital-doctors": case "lab-options": return WORK;
            case "slots": case "audit": return ALWAYS;
            default: return -1;
        }
    }
    public static String[] affected(String route) {
        switch (route) {
            case "book": case "cancel": return new String[]{"appointments", "slots", "day", "registry"};
            case "visit-start": case "visit-finish": return new String[]{"day", "appointments", "card", "orders"};
            case "contacts": return new String[]{"profile"};
            case "register": case "admit": case "transfer": case "discharge":
                return new String[]{"registry", "inpatients", "wards", "hospital-history"};
            case "lab-complete": return new String[]{"lab-options", "orders"};
            default: return new String[0];
        }
    }
}
