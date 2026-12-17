package ru.course.medklinik.server;

import com.google.gson.Gson;
import com.google.gson.JsonObject;
import com.google.gson.JsonParser;
import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import com.sun.net.httpserver.HttpsConfigurator;
import com.sun.net.httpserver.HttpsServer;
import java.io.IOException;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.GeneralSecurityException;
import java.security.KeyStore;
import java.security.SecureRandom;
import java.sql.*;
import java.time.*;
import java.util.*;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.LinkedBlockingDeque;
import java.util.concurrent.Executors;
import javax.net.ssl.KeyManagerFactory;
import javax.net.ssl.SSLContext;
import org.mindrot.jbcrypt.BCrypt;

public final class MedServer {
    private static final Gson JSON = new Gson();
    private static final SecureRandom RANDOM = new SecureRandom();
    private static final Map<String, Login> SESSIONS = new ConcurrentHashMap<>();
    private static final ZoneId MOSCOW = ZoneId.of("Europe/Moscow");
    private static final String DB = System.getenv().getOrDefault("MED_DB_URL", "jdbc:postgresql://127.0.0.1:55448/medklinik");
    private static final String LAN_ADDRESS = System.getenv().getOrDefault("MED_LAN_ADDRESS", "");
    private static final String SERVICE_USER = System.getenv().getOrDefault("MED_DB_USER", "");
    private static final char[] SERVICE_PASSWORD = readServicePassword();
    private static final String DUMMY_HASH = BCrypt.hashpw("unused-" + System.nanoTime(), BCrypt.gensalt(10));
    private static final class Login {
        final String user, password;
        final Long accountId;
        final Instant until;
        Identity identity;
        Login(String user, String password, Long accountId, Instant until) {
            this.user = user; this.password = password; this.accountId = accountId; this.until = until;
        }
    }
    private record Identity(Map<String, Object> account, List<Map<String, Object>> roles, long checkedAt) {}
    private record IdleConnection(Connection c, long returnedAt) {}
    private record Borrowed(Connection c, boolean reused) {}
    private static final long IDENTITY_TTL = Duration.ofSeconds(60).toNanos();
    private static final long VALIDATE_AFTER = Duration.ofSeconds(30).toNanos();
    private static final int POOL_SIZE = 4;
    private static final LinkedBlockingDeque<IdleConnection> POOL = new LinkedBlockingDeque<>();
    private static final class Db implements AutoCloseable {
        final Connection c; private final boolean pooled;
        Db(Connection c, boolean pooled) { this.c = c; this.pooled = pooled; }
        @Override public void close() {
            try {
                if (pooled && !c.isClosed()) {
                    c.rollback();
                    if (POOL.size() < POOL_SIZE && POOL.offerFirst(new IdleConnection(c, System.nanoTime()))) return;
                }
            } catch (SQLException ignored) { }
            try { c.close(); } catch (SQLException ignored) { }
        }
    }
    private static final class Problem extends RuntimeException {
        final int status;
        Problem(int status, String message) { super(message); this.status = status; }
    }

    private static char[] readServicePassword() {
        String file = System.getenv().getOrDefault("MED_DB_PASSWORD_FILE", "");
        if (SERVICE_USER.isBlank()) return null;
        if (file.isBlank()) throw new IllegalStateException("MED_DB_PASSWORD_FILE is required with MED_DB_USER");
        try { return Files.readString(Path.of(file)).strip().toCharArray(); }
        catch (IOException e) { throw new IllegalStateException("Cannot read MED_DB_PASSWORD_FILE", e); }
    }

    public static void main(String[] args) throws IOException, GeneralSecurityException {
        int port = Integer.parseInt(System.getenv().getOrDefault("MED_PORT", "8877"));
        HttpServer server = HttpServer.create(new InetSocketAddress("127.0.0.1", port), 0);
        try {
            if (!LAN_ADDRESS.isBlank()) startLanServer();
            startServer(server);
        } catch (IOException | GeneralSecurityException e) {
            server.stop(0);
            throw e;
        }
        System.out.println("MedKlinik: http://127.0.0.1:" + port + "/api/health");
    }

    private static void startLanServer() throws IOException, GeneralSecurityException {
        Path keystorePath = Path.of(System.getenv("MED_TLS_KEYSTORE"));
        char[] password = Files.readString(Path.of(System.getenv("MED_TLS_PASSWORD_FILE"))).strip().toCharArray();
        SSLContext ssl = SSLContext.getInstance("TLS");
        try {
            KeyStore keys = KeyStore.getInstance("PKCS12");
            try (var input = Files.newInputStream(keystorePath)) { keys.load(input, password); }
            KeyManagerFactory managers = KeyManagerFactory.getInstance(KeyManagerFactory.getDefaultAlgorithm());
            managers.init(keys, password);
            ssl.init(managers.getKeyManagers(), null, RANDOM);
        } finally { Arrays.fill(password, '\0'); }

        HttpsServer lan = HttpsServer.create(new InetSocketAddress(LAN_ADDRESS, 9443), 0);
        lan.setHttpsConfigurator(new HttpsConfigurator(ssl));
        startServer(lan);
        System.out.println("MedKlinik: https://" + LAN_ADDRESS + ":9443/api/health");
    }

    private static void startServer(HttpServer server) {
        server.createContext("/api/", MedServer::handle);
        server.setExecutor(Executors.newFixedThreadPool(8));
        server.start();
    }

    private static void handle(HttpExchange h) throws IOException {
        try {
            String route = h.getRequestURI().getPath().substring(5);
            if (route.equals("health") && h.getRequestMethod().equals("GET")) {
                send(h, 200, Map.of("ok", true, "lanAddress", LAN_ADDRESS));
                return;
            }
            if (!h.getRequestMethod().equals("POST")) throw new Problem(405, "Используйте POST");
            byte[] data = h.getRequestBody().readNBytes(24_577);
            if (data.length > 24_576) throw new Problem(413, "Слишком много данных");
            JsonObject b = JsonParser.parseString(new String(data, StandardCharsets.UTF_8)).getAsJsonObject();
            if (route.equals("login")) { login(h, b); return; }
            String token = Objects.toString(h.getRequestHeaders().getFirst("Authorization"), "");
            Login user = SESSIONS.get(token);
            if (user == null || user.until.isBefore(Instant.now())) {
                SESSIONS.remove(token);
                throw new Problem(401, "Войдите в кабинет снова");
            }
            if (route.equals("logout")) { SESSIONS.remove(token); send(h, 200, Map.of("ok", true)); return; }
            Object result;
            synchronized (user) {
                try (Db db = connect(user)) {
                    Connection c = db.c;
                    try {
                        Identity identity = user.identity;
                        if (identity == null || System.nanoTime() - identity.checkedAt >= IDENTITY_TTL) {
                            user.identity = null;
                            identity = identity(c, false, null);
                        }
                        result = dispatch(c, route, b, identity.account);
                        c.commit();
                        user.identity = route.equals("contacts") ? null : identity;
                    } catch (Exception e) { c.rollback(); throw e; }
                }
            }
            send(h, 200, Map.of("data", result));
        } catch (Problem e) {
            send(h, e.status, Map.of("error", e.getMessage()));
        } catch (SQLException e) {
            String state = Objects.toString(e.getSQLState(), "");
            int status = switch (state) {
                case "28P01", "28000" -> 401;
                case "42501" -> 403;
                case "23P01", "23505", "40001", "40P01" -> 409;
                case "22001", "22007", "22008", "23514" -> 400;
                case "23502", "23503", "P0002", "22P02" -> 422;
                default -> 503;
            };
            String msg = switch (status) {
                case 401 -> "Проверьте логин и пароль";
                case 403 -> "Недостаточно прав для этого действия";
                case 409 -> "Время занято или запись уже существует. Обновите список";
                case 400, 422 -> "Данные не прошли проверку. Проверьте поля и состояние записи";
                default -> "PostgreSQL недоступен. Повторите попытку";
            };
            if (status == 503) System.err.println("Database SQL state: " + state + " " + e.getMessage());
            send(h, status, Map.of("error", msg));
        } catch (IllegalArgumentException | IllegalStateException | com.google.gson.JsonParseException e) {
            send(h, 400, Map.of("error", "Проверьте заполнение полей"));
        } catch (Exception e) {
            System.err.println(e.getClass().getName() + ": " + e.getMessage());
            send(h, 500, Map.of("error", "Не удалось выполнить операцию"));
        } finally { h.close(); }
    }

    private static void login(HttpExchange h, JsonObject b) throws SQLException, IOException {
        String login = str(b, "login").toLowerCase(Locale.ROOT);
        String password = str(b, "password");
        if (!login.matches("[a-z][a-z0-9_]{2,62}") || password.isEmpty() || password.length() > 128)
            throw new Problem(401, "Проверьте логин и пароль");
        Login user = new Login(login, SERVICE_USER.isBlank() ? password : null, null,
                Instant.now().plus(Duration.ofHours(4)));
        Identity identity;
        try (Db db = connect(SERVICE_USER.isBlank() ? user : null)) {
            Connection c = db.c;
            try {
                if (!SERVICE_USER.isBlank()) {
                    long accountId = verifyPassword(c, login, password);
                    user = new Login(login, null, accountId, user.until);
                }
                identity = identity(c, !SERVICE_USER.isBlank(), user.accountId);
                c.commit();
                user.identity = identity;
            } catch (SQLException | RuntimeException e) { c.rollback(); throw e; }
        }
        SESSIONS.entrySet().removeIf(x -> x.getValue().until.isBefore(Instant.now()));
        byte[] random = new byte[32]; RANDOM.nextBytes(random);
        String token = Base64.getUrlEncoder().withoutPadding().encodeToString(random);
        SESSIONS.put(token, user);
        send(h, 200, Map.of("token", token, "account", identity.account, "roles", identity.roles));
    }

    private static long verifyPassword(Connection c, String login, String password) throws SQLException {
        Map<String, Object> row = first(batch(c, """
                SAVEPOINT med_login_hash;
                SELECT account_id, password_hash FROM project.app_login_hash(?);
                ROLLBACK TO SAVEPOINT med_login_hash;
                RELEASE SAVEPOINT med_login_hash
                """, login).get(0));
        String hash = Objects.toString(row.get("password_hash"), "");
        boolean ok;
        try { ok = BCrypt.checkpw(password, hash.startsWith("$2") ? hash : DUMMY_HASH) && hash.startsWith("$2"); }
        catch (IllegalArgumentException e) { ok = false; }
        if (!ok) throw new Problem(401, "Проверьте логин и пароль");
        return ((Number) row.get("account_id")).longValue();
    }

    private static final String CONFIG_SQL =
            "SELECT set_config('TimeZone', 'Europe/Moscow', true), set_config('project.app_account_id', ?, true)";

    private static Db connect(Login user) throws SQLException {
        boolean service = !SERVICE_USER.isBlank();
        Borrowed borrowed = service ? borrow() : new Borrowed(open(user), false);
        Connection c = borrowed.c;
        for (int attempt = 0; ; attempt++) {
            try {
                try (PreparedStatement p = prepare(c, CONFIG_SQL,
                        service && user != null ? Long.toString(user.accountId) : "")) {
                    p.execute();
                }
                return new Db(c, service);
            } catch (SQLException e) {
                boolean broken = Objects.toString(e.getSQLState(), "").startsWith("08");
                try { broken |= c.isClosed(); } catch (SQLException ignored) { broken = true; }
                try { c.close(); } catch (SQLException ignored) { }
                if (!service || !borrowed.reused || attempt != 0 || !broken) throw e;
                c = open(null);
            }
        }
    }

    private static Borrowed borrow() throws SQLException {
        for (IdleConnection idle; (idle = POOL.pollFirst()) != null; ) {
            Connection c = idle.c;
            try {
                if (System.nanoTime() - idle.returnedAt <= VALIDATE_AFTER || c.isValid(2))
                    return new Borrowed(c, true);
            } catch (SQLException ignored) { }
            try { c.close(); } catch (SQLException ignored) { }
        }
        return new Borrowed(open(null), false);
    }

    private static Connection open(Login user) throws SQLException {
        Properties props = new Properties();
        if (SERVICE_USER.isBlank()) {
            props.setProperty("user", user.user); props.setProperty("password", user.password);
        } else {
            props.setProperty("user", SERVICE_USER); props.setProperty("password", new String(SERVICE_PASSWORD));
            props.setProperty("ApplicationName", "MedServer");
            props.setProperty("tcpKeepAlive", "true");
        }
        props.setProperty("connectTimeout", "6"); props.setProperty("socketTimeout", "15");
        Connection c = DriverManager.getConnection(DB, props);
        try { c.setAutoCommit(false); return c; }
        catch (SQLException e) { c.close(); throw e; }
    }

    private static final String ACCOUNT_SQL = """
            SELECT a.account_id, a.login, a.patient_id, a.employee_id, a.status,
                   coalesce(p.first_name, e.first_name) first_name,
                   coalesce(p.surname, e.surname) surname, p.birth_date, p.phone, p.email, m.card_number
            FROM project.account a LEFT JOIN project.patient p USING (patient_id)
            LEFT JOIN project.employee e USING (employee_id)
            LEFT JOIN project.medical_card m ON m.patient_id = p.patient_id
            WHERE a.account_id = project.current_account_id()
            """;

    private static Identity identity(Connection c, boolean setAccount, Long accountId) throws SQLException {
        long checkedAt = System.nanoTime();
        List<List<Map<String, Object>>> results = batch(c,
                (setAccount ? CONFIG_SQL + ";" : "") + ACCOUNT_SQL + ";SELECT * FROM project.mobile_my_roles()",
                setAccount ? new Object[]{Long.toString(accountId)} : new Object[0]);
        int offset = setAccount ? 1 : 0;
        Map<String, Object> account = first(results.get(offset));
        List<Map<String, Object>> roles = results.get(offset + 1);
        if (account.get("account_id") == null || !"active".equals(account.get("status")) || roles.isEmpty())
            throw new Problem(401, "Учётная запись недоступна");
        return new Identity(account, roles, checkedAt);
    }

    private static Object dispatch(Connection c, String route, JsonObject b, Map<String, Object> a) throws SQLException {
        return switch (route) {
            case "profile" -> a;
            case "contacts" -> update(c, "UPDATE project.patient SET phone=?, email=? WHERE patient_id=?",
                optional(b, "phone", 32), optional(b, "email", 254), a.get("patient_id"));
            case "doctors" -> rows(c, """
                SELECT w.work_id, e.first_name, e.surname, s.name specialty, d.name department, b.name building
                FROM project.work_assignment w JOIN project.employee e USING (employee_id)
                JOIN project.specialty s USING (specialty_id) JOIN project.department d USING (department_id)
                JOIN project.building b USING (building_id)
                JOIN project.position_action pa ON pa.position_id=w.position_id AND pa.action_code='consultation'
                WHERE d.kind='outpatient' AND w.started_at<=now() AND (w.ended_at IS NULL OR w.ended_at>now())
                ORDER BY e.surname,e.first_name LIMIT 100
                """);
            case "slots" -> rows(c, "SELECT starts_at FROM project.mobile_free_slots(?,?,?)",
                id(b,"work"), LocalDate.parse(str(b,"day")), 30);
            case "appointments" -> rows(c, """
                SELECT a.appointment_id, a.planned_at, a.duration_minutes, a.status,
                       e.first_name, e.surname, d.name department, b.name building, s.name specialty
                FROM project.appointment a JOIN project.medical_card m USING(card_id)
                JOIN project.work_assignment w ON w.work_id=a.doctor_work_id JOIN project.employee e USING(employee_id)
                JOIN project.department d USING(department_id) JOIN project.building b USING(building_id)
                LEFT JOIN project.specialty s USING(specialty_id)
                WHERE m.patient_id=? ORDER BY a.planned_at DESC LIMIT 100
                """, a.get("patient_id"));
            case "book" -> book(c, b, a);
            case "cancel" -> update(c, """
                UPDATE project.appointment SET status='cancelled', cancellation_reason=?
                WHERE appointment_id=? AND status='scheduled' AND planned_at>now()
                """, required(b, "reason", 280), id(b,"appointment"));
            case "card" -> card(c, a);
            case "orders" -> orders(c, a);
            case "hospital-history" -> hospitalHistory(c, a);
            case "day" -> staffDay(c, b, a);
            case "visit-start" -> update(c, """
                UPDATE project.appointment SET status='in_progress',actual_started_at=clock_timestamp()
                WHERE appointment_id=? AND status='scheduled' AND planned_at<=clock_timestamp()
                  AND doctor_work_id IN (SELECT work_id FROM project.work_assignment WHERE employee_id=project.current_employee_id())
                """, id(b,"appointment"));
            case "visit-finish" -> finishVisit(c, b);
            case "visit-options" -> Map.of("diagnoses", rows(c, "SELECT diagnosis_id, icd_code, name FROM project.diagnosis ORDER BY icd_code LIMIT 100"),
                "services", rows(c, "SELECT service_id, name FROM project.service WHERE kind='study' ORDER BY name LIMIT 100"));
            case "registry" -> registry(c);
            case "register" -> register(c,b);
            case "inpatients" -> inpatients(c);
            case "wards" -> rows(c, """
                SELECT w.ward_id,w.number,d.name department,b.name building FROM project.ward w
                JOIN project.department d USING(department_id) JOIN project.building b USING(building_id)
                ORDER BY b.name,d.name,w.number
                """);
            case "hospital-doctors" -> rows(c, """
                SELECT w.work_id,e.first_name,e.surname,d.name department FROM project.work_assignment w
                JOIN project.department d USING(department_id) JOIN project.employee e USING(employee_id)
                JOIN project.position p USING(position_id)
                WHERE d.kind='inpatient' AND p.category='doctor' AND w.started_at<=now() AND (w.ended_at IS NULL OR w.ended_at>now())
                ORDER BY e.surname
                """);
            case "admit" -> one(c, "SELECT project.admit_patient(?,?,clock_timestamp(),?,?) hospitalization_id",
                id(b,"card"),id(b,"ward"),required(b,"reason",280),optionalId(b,"doctor"));
            case "transfer" -> one(c, "SELECT project.transfer_patient(?,?,clock_timestamp(),?) transferred",
                id(b,"hospitalization"),id(b,"ward"),optionalId(b,"doctor"));
            case "discharge" -> one(c, "SELECT project.discharge_patient(?,clock_timestamp(),?,?) discharged",
                id(b,"hospitalization"),required(b,"outcome",40),nullable(b,"recommendations"));
            case "organization" -> organization(c);
            case "audit" -> audit(c);
            case "lab-options" -> labOptions(c);
            case "lab-complete" -> finishStudy(c,b);
            default -> throw new Problem(404, "Действие недоступно");
        };
    }

    private static Object book(Connection c, JsonObject b, Map<String, Object> account) throws SQLException {
        long work = id(b,"work");
        OffsetDateTime start = OffsetDateTime.parse(str(b,"start"));
        long card = account.get("patient_id") == null ? id(b,"card") : ((Number) one(c,
            "SELECT card_id FROM project.medical_card WHERE patient_id=?", account.get("patient_id")).get("card_id")).longValue();
        if (!start.toInstant().isAfter(Instant.now())) throw new Problem(422,"Выберите будущее время");
        Long previous = optionalId(b,"reschedule");
        if (previous != null) {
            update(c, """
                UPDATE project.appointment SET status='cancelled', cancellation_reason='Перенос записи'
                WHERE appointment_id=? AND card_id=? AND status='scheduled' AND planned_at>now() AND planned_at<>?
                """, previous, card, start);
        }
        return one(c, """
            INSERT INTO project.appointment(card_id,doctor_work_id,planned_at,duration_minutes,complaints)
            VALUES(?,?,?,30,?) RETURNING appointment_id, planned_at, duration_minutes, status
            """, card,work,start,nullable(b,"reason"));
    }

    private static Object card(Connection c, Map<String,Object> a) throws SQLException {
        Object patient = a.get("patient_id");
        List<List<Map<String, Object>>> result = batch(c, """
                SELECT card_id,card_number,blood_group,rh,opened_on FROM project.medical_card WHERE patient_id=?;
                SELECT d.icd_code,d.name,pd.kind,pd.confirmation,pd.recorded_at,e.first_name,e.surname
                FROM project.patient_diagnosis pd JOIN project.diagnosis d USING(diagnosis_id)
                LEFT JOIN project.appointment ap USING(appointment_id) LEFT JOIN project.hospitalization h USING(hospitalization_id)
                JOIN project.medical_card m ON m.card_id=coalesce(ap.card_id,h.card_id)
                JOIN project.work_assignment w ON w.work_id=pd.author_work_id JOIN project.employee e USING(employee_id)
                WHERE m.patient_id=? AND pd.voided_at IS NULL ORDER BY pd.recorded_at DESC LIMIT 40;
                SELECT a.name,p.reaction FROM project.patient_allergy p JOIN project.allergen a USING(allergen_id)
                JOIN project.medical_card m USING(card_id) WHERE m.patient_id=? ORDER BY a.name
                """, patient, patient, patient);
        return Map.of("card", first(result.get(0)), "diagnoses", result.get(1), "allergies", result.get(2));
    }

    private static List<Map<String,Object>> orders(Connection c, Map<String,Object> a) throws SQLException {
        return rows(c,"""
            SELECT o.order_id,o.ordered_at,s.name,s.kind,summary.status,e.first_name,e.surname,
                result.completed_at,result.method,result.conclusion,result.result,result.department,
                result.reporter_first_name,result.reporter_surname
            FROM project.medical_order o JOIN project.order_summary summary USING(order_id)
            JOIN project.service s ON s.service_id=o.service_id
            JOIN project.work_assignment w ON w.work_id=o.author_work_id JOIN project.employee e USING(employee_id)
            LEFT JOIN project.appointment ap ON ap.appointment_id=o.appointment_id
            LEFT JOIN project.hospitalization h ON h.hospitalization_id=o.hospitalization_id
            JOIN project.medical_card m ON m.card_id=coalesce(ap.card_id,h.card_id)
            LEFT JOIN LATERAL (
                SELECT x.completed_at,t.method,t.conclusion,x.result,d.name department,
                       reporter.first_name reporter_first_name,reporter.surname reporter_surname
                FROM project.order_execution x LEFT JOIN project.study t USING(execution_id)
                JOIN project.department d ON d.department_id=x.department_id
                LEFT JOIN LATERAL (
                    SELECT re.first_name,re.surname FROM project.execution_participant ep
                    JOIN project.work_assignment rw ON rw.work_id=ep.work_id
                    JOIN project.employee re ON re.employee_id=rw.employee_id
                    WHERE ep.execution_id=x.execution_id AND ep.role_code='reporter'
                    ORDER BY ep.work_id LIMIT 1
                ) reporter ON true
                WHERE x.order_id=o.order_id AND x.status='completed' ORDER BY x.completed_at DESC LIMIT 1
            ) result ON true
            WHERE m.patient_id=? ORDER BY o.ordered_at DESC LIMIT 80
            """, a.get("patient_id"));
    }

    private static Object hospitalHistory(Connection c, Map<String,Object> a) throws SQLException {
        return rows(c,"""
            SELECT h.hospitalization_id,h.admitted_at,h.discharged_at,h.outcome,h.recommendations,
                   p.started_at,p.ended_at,w.number,d.name department,b.name building,
                   doctor.first_name doctor_first_name,doctor.surname doctor_surname
            FROM project.hospitalization h JOIN project.medical_card m USING(card_id)
            JOIN project.placement p USING(hospitalization_id) JOIN project.ward w USING(ward_id)
            JOIN project.department d USING(department_id) JOIN project.building b USING(building_id)
            LEFT JOIN LATERAL (
                SELECT e.first_name,e.surname FROM project.attending_physician ap
                JOIN project.work_assignment wa ON wa.work_id=ap.doctor_work_id
                JOIN project.employee e ON e.employee_id=wa.employee_id
                WHERE ap.hospitalization_id=h.hospitalization_id
                ORDER BY ap.started_at DESC LIMIT 1
            ) doctor ON true
            WHERE m.patient_id=? ORDER BY h.admitted_at DESC,p.started_at DESC LIMIT 100
            """, a.get("patient_id"));
    }

    private static Object staffDay(Connection c, JsonObject b, Map<String,Object> a) throws SQLException {
        LocalDate day=LocalDate.parse(str(b,"day"));
        return rows(c,"""
            SELECT ap.appointment_id,ap.planned_at,ap.duration_minutes,ap.status,ap.actual_started_at,ap.complaints,
                   p.first_name,p.surname,m.card_number,d.name department
            FROM project.appointment ap JOIN project.medical_card m USING(card_id) JOIN project.patient p USING(patient_id)
            JOIN project.work_assignment w ON w.work_id=ap.doctor_work_id JOIN project.department d USING(department_id)
            WHERE w.employee_id=? AND ap.planned_at>=? AND ap.planned_at<?
            ORDER BY ap.planned_at LIMIT 100
            """,a.get("employee_id"),day.atStartOfDay(MOSCOW).toOffsetDateTime(),day.plusDays(1).atStartOfDay(MOSCOW).toOffsetDateTime());
    }

    private static Object finishVisit(Connection c, JsonObject b) throws SQLException {
        long visit=id(b,"appointment");
        Map<String,Object> row=one(c,"""
            SELECT doctor_work_id FROM project.appointment
            WHERE appointment_id=? AND status='in_progress'
              AND doctor_work_id IN (SELECT work_id FROM project.work_assignment WHERE employee_id=project.current_employee_id())
            FOR UPDATE
            """,visit);
        if(row.isEmpty()) throw new Problem(409,"Приём уже завершён или недоступен");
        Object work=row.get("doctor_work_id");
        Long diagnosis=optionalId(b,"diagnosis");
        if(diagnosis!=null) exec(c,"""
            INSERT INTO project.patient_diagnosis (appointment_id,diagnosis_id,author_work_id,kind,confirmation)
            VALUES(?,?,?,'primary','suspected')
            """,visit,diagnosis,work);
        Long service=optionalId(b,"service");
        if(service!=null) exec(c,"""
            INSERT INTO project.medical_order (appointment_id,author_work_id,service_id,instructions) VALUES(?,?,?,?)
            """,visit,work,service,nullable(b,"recommendations"));
        return update(c,"""
            UPDATE project.appointment SET status='completed',actual_completed_at=clock_timestamp(),complaints=?,examination=?,recommendations=?,result=?
            WHERE appointment_id=?
            """,nullable(b,"complaints"),nullable(b,"examination"),nullable(b,"recommendations"),required(b,"result",2000),visit);
    }

    private static Object registry(Connection c) throws SQLException {
        List<List<Map<String, Object>>> result = batch(c, """
            SELECT p.patient_id,p.surname,p.first_name,p.birth_date,m.card_id,m.card_number
            FROM project.patient p LEFT JOIN project.medical_card m USING(patient_id) ORDER BY p.patient_id DESC LIMIT 80;
            SELECT a.appointment_id,a.status,a.planned_at,p.surname,p.first_name
            FROM project.appointment a JOIN project.medical_card m USING(card_id) JOIN project.patient p USING(patient_id)
            WHERE a.planned_at>=CURRENT_DATE AND a.status IN ('scheduled','in_progress') ORDER BY a.planned_at LIMIT 30
            """);
        return Map.of("patients", result.get(0), "appointments", result.get(1));
    }

    private static Object register(Connection c, JsonObject b) throws SQLException {
        Map<String,Object> p=one(c,"""
            INSERT INTO project.patient(surname,first_name,patronymic,birth_date,sex,phone,email)
            VALUES(?,?,?,?,?,?,?) RETURNING patient_id,surname,first_name
            """,required(b,"surname",50),required(b,"name",50),optional(b,"patronymic",50),LocalDate.parse(str(b,"birth")),
            nullable(b,"sex"),optional(b,"phone",32),optional(b,"email",254));
        Long key=((Number)p.get("patient_id")).longValue();
        p.putAll(one(c,"INSERT INTO project.medical_card(patient_id,card_number) VALUES(?,?) RETURNING card_id,card_number",key,"МК-"+key));
        return p;
    }

    private static Object inpatients(Connection c) throws SQLException {
        return rows(c,"""
            SELECT i.hospitalization_id,i.admitted_at,w.number,d.name department,p.first_name,p.surname,m.card_number,
                   e.first_name doctor_first_name,e.surname doctor_surname
            FROM project.current_inpatients i JOIN project.ward w USING(ward_id) JOIN project.department d ON d.department_id=i.department_id
            JOIN project.medical_card m ON m.card_id=i.card_id JOIN project.patient p ON p.patient_id=m.patient_id
            LEFT JOIN project.attending_physician ap ON ap.hospitalization_id=i.hospitalization_id AND ap.ended_at IS NULL
            LEFT JOIN project.work_assignment wa ON wa.work_id=ap.doctor_work_id LEFT JOIN project.employee e ON e.employee_id=wa.employee_id
            ORDER BY i.admitted_at DESC LIMIT 100
            """);
    }

    private static Object organization(Connection c) throws SQLException {
        List<List<Map<String, Object>>> result = batch(c, """
                SELECT name,phone,email FROM project.organization LIMIT 1;
                SELECT b.name building,d.name,d.kind,count(w.ward_id) wards
                FROM project.building b JOIN project.department d USING(building_id) LEFT JOIN project.ward w USING(department_id)
                GROUP BY b.name,d.name,d.kind ORDER BY b.name,d.name;
                SELECT e.first_name,e.surname,p.name position,d.name department,w.started_at
                FROM project.work_assignment w JOIN project.employee e USING(employee_id) JOIN project.position p USING(position_id)
                JOIN project.department d USING(department_id) WHERE w.ended_at IS NULL ORDER BY e.surname LIMIT 80
                """);
        return Map.of("organization", first(result.get(0)), "departments", result.get(1), "staff", result.get(2));
    }

    private static Object audit(Connection c) throws SQLException {
        List<List<Map<String, Object>>> result = batch(c, """
            SELECT l.happened_at,coalesce(acc.login,l.database_login::text) database_login,l.table_name,l.operation
            FROM project.audit_log l LEFT JOIN project.account acc ON acc.account_id=l.actor_account_id
            WHERE l.table_name IN ('appointment','patient_diagnosis','medical_order','order_execution','hospitalization','placement','account_role')
            AND l.actor_account_id IS NOT NULL
            ORDER BY l.audit_id DESC LIMIT 50;
                SELECT a.login,r.name,ar.granted_at,ar.revoked_at,e.first_name,e.surname
                FROM project.account_role ar JOIN project.account a USING(account_id) JOIN project.role r USING(role_id)
                JOIN project.employee e ON e.employee_id=ar.granted_by_employee_id ORDER BY ar.granted_at DESC LIMIT 40
            """);
        return Map.of("log", result.get(0), "roles", result.get(1));
    }

    private static Object labOptions(Connection c) throws SQLException {
        return Map.of("pending",rows(c,"""
            SELECT o.order_id,o.ordered_at,s.name,e.first_name,e.surname,m.card_number
            FROM project.order_summary os JOIN project.medical_order o USING(order_id) JOIN project.service s ON s.service_id=o.service_id
            JOIN project.work_assignment w ON w.work_id=o.author_work_id JOIN project.employee e USING(employee_id)
            LEFT JOIN project.appointment a ON a.appointment_id=o.appointment_id
            LEFT JOIN project.hospitalization h ON h.hospitalization_id=o.hospitalization_id
            LEFT JOIN project.medical_card m ON m.card_id=coalesce(a.card_id,h.card_id)
            WHERE s.kind='study' AND os.status='pending' ORDER BY o.ordered_at DESC LIMIT 40
            """),"work",rows(c,"""
                SELECT w.work_id,w.department_id,d.name department FROM project.work_assignment w
                JOIN project.department d USING(department_id) WHERE w.employee_id=project.current_employee_id()
                AND w.started_at<=now() AND (w.ended_at IS NULL OR w.ended_at>now()) ORDER BY w.work_id
                """));
    }

    private static Object finishStudy(Connection c, JsonObject b) throws SQLException {
        long order=id(b,"order"); long work=id(b,"work");
        Map<String,Object> placement=one(c,"""
            SELECT department_id FROM project.work_assignment WHERE work_id=? AND employee_id=project.current_employee_id()
            """,work);
        if(placement.isEmpty()) throw new Problem(403,"Выберите своё подразделение");
        if (!one(c,"SELECT o.order_id FROM project.medical_order o JOIN project.service s USING(service_id) WHERE o.order_id=? AND s.kind='study' AND o.cancelled_at IS NULL",order).isEmpty()) {
            one(c,"SELECT pg_advisory_xact_lock(?)",order);
            if(!"pending".equals(one(c,"SELECT status FROM project.order_summary WHERE order_id=?",order).get("status")))
                throw new Problem(409,"Исследование уже начато");
            Object execution=one(c,"INSERT INTO project.order_execution(order_id,department_id) VALUES(?,?) RETURNING execution_id",
                order,placement.get("department_id")).get("execution_id");
            exec(c,"INSERT INTO project.execution_participant VALUES(?,?,'performer'),(?,?,'reporter')",execution,work,execution,work);
            String conclusion=required(b,"conclusion",4000);
            exec(c,"INSERT INTO project.study(execution_id,method,conclusion) VALUES(?,?,?)",execution,required(b,"method",150),conclusion);
            exec(c,"UPDATE project.order_execution SET status='completed',completed_at=clock_timestamp(),result=? WHERE execution_id=?",conclusion,execution);
            return Map.of("execution_id",execution);
        }
        throw new Problem(409,"Назначение уже выполняется или завершено");
    }

    private static List<List<Map<String, Object>>> batch(Connection c, String sql, Object... args) throws SQLException {
        try (PreparedStatement p = prepare(c, sql, args)) {
            List<List<Map<String, Object>>> result = new ArrayList<>();
            boolean hasResult = p.execute();
            while (hasResult || p.getUpdateCount() != -1) {
                if (hasResult) {
                    try (ResultSet rs = p.getResultSet()) { result.add(readRows(rs)); }
                }
                hasResult = p.getMoreResults();
            }
            return result;
        }
    }
    private static List<Map<String,Object>> rows(Connection c,String sql,Object... args) throws SQLException {
        try(PreparedStatement p=prepare(c,sql,args);ResultSet rs=p.executeQuery()) {
            return readRows(rs);
        }
    }
    private static List<Map<String,Object>> readRows(ResultSet rs) throws SQLException {
        List<Map<String,Object>> result=new ArrayList<>();
        ResultSetMetaData fields=rs.getMetaData();
        while(rs.next()) {
            Map<String,Object> row=new LinkedHashMap<>();
            for(int i=1;i<=fields.getColumnCount();i++) {
                Object v=rs.getObject(i);
                if(v instanceof Timestamp) v=rs.getObject(i,OffsetDateTime.class).toString();
                else if(v instanceof java.sql.Date || v instanceof org.postgresql.util.PGobject) v=v.toString();
                row.put(fields.getColumnLabel(i),v);
            }
            result.add(row);
        }
        return result;
    }
    private static Map<String,Object> first(List<Map<String,Object>> rows) {
        return rows.isEmpty() ? new LinkedHashMap<>() : rows.get(0);
    }
    private static Map<String,Object> one(Connection c,String sql,Object... args) throws SQLException {
        return first(rows(c,sql,args));
    }
    private static int exec(Connection c,String sql,Object... args) throws SQLException {
        try(PreparedStatement p=prepare(c,sql,args)) { return p.executeUpdate(); }
    }
    private static Object update(Connection c,String sql,Object... args) throws SQLException {
        if(exec(c,sql,args)!=1) throw new Problem(409,"Запись недоступна или её состояние изменилось");
        return Map.of("saved", true);
    }
    private static PreparedStatement prepare(Connection c,String sql,Object... args) throws SQLException {
        PreparedStatement p=c.prepareStatement(sql);
        try { p.setQueryTimeout(8); for(int i=0;i<args.length;i++) p.setObject(i+1,args[i]); return p; }
        catch(SQLException e) { p.close(); throw e; }
    }
    private static String str(JsonObject b,String k) { return b.has(k)&&!b.get(k).isJsonNull()?b.get(k).getAsString().strip():""; }
    private static String nullable(JsonObject b,String k) { String v=str(b,k);return v.isEmpty()?null:v; }
    private static String optional(JsonObject b,String k,int size) {
        String v=nullable(b,k); if(v!=null&&v.length()>size) throw new Problem(400,"Проверьте поля: значение длиннее "+size+" символов");return v;
    }
    private static String required(JsonObject b,String k,int size) {
        String v=str(b,k); if(v.isEmpty()||v.length()>size) throw new Problem(400,"Заполните обязательные поля");return v;
    }
    private static long id(JsonObject b,String k) { long v=Long.parseLong(str(b,k)); if(v<=0) throw new IllegalArgumentException();return v; }
    private static Long optionalId(JsonObject b,String k) {return str(b,k).isEmpty()?null:id(b,k);}
    private static void send(HttpExchange h,int status,Object value) throws IOException {
        byte[] bytes=JSON.toJson(value).getBytes(StandardCharsets.UTF_8);
        h.getResponseHeaders().set("Content-Type","application/json; charset=utf-8");
        h.getResponseHeaders().set("Cache-Control","no-store");
        h.sendResponseHeaders(status,bytes.length);
        h.getResponseBody().write(bytes);
    }
}
