package ru.course.medklinik.data;

import java.time.*;
import java.util.*;
import java.util.function.*;
import org.json.JSONObject;
import org.junit.Test;
import ru.course.medklinik.data.cache.*;
import ru.course.medklinik.data.remote.*;
import ru.course.medklinik.data.repository.*;
import ru.course.medklinik.model.*;
import static org.junit.Assert.*;

public class CacheTest {
    private static final class TestClock extends Clock {
        long now;
        public ZoneId getZone() { return ZoneOffset.UTC; }
        public Clock withZone(ZoneId zone) { return this; }
        public Instant instant() { return Instant.ofEpochMilli(now); }
    }
    private static final class Result<T> implements Callback<T> {
        final List<T> values = new ArrayList<>();
        ApiError error;
        int completions;
        boolean force;
        public boolean forceRefresh() { return force; }
        public void onComplete() { completions++; }
        public void onSuccess(T value) { values.add(value); }
        public void onError(ApiError error) { this.error = error; }
    }
    private static final class Network {
        int calls;
        Consumer<JSONObject> success;
        Consumer<ApiError> failure;
        <T> void send(Function<JSONObject, T> parse, Callback<T> callback) {
            calls++;
            success = data -> callback.onSuccess(parse.apply(data));
            failure = callback::onError;
        }
        void answer(String value) { success.accept(Json.args("value", value)); }
    }
    private static final class Reads extends Repository {
        final Network network = new Network();
        Reads(MemoryCache cache) { super(null, cache); }
        void read(String route, JSONObject args, Callback<String> callback) {
            request(route, args, data -> Json.text(data, "value"), callback);
        }
        @Override protected <T> void transport(String route, JSONObject args, Function<JSONObject,T> parse, Callback<T> callback) {
            network.send(parse, callback);
        }
    }
    private final TestClock clock = new TestClock();
    private final MemoryCache cache = new MemoryCache(clock);
    private final Reads reads = new Reads(cache);
    private void seed(String route) {
        MemoryCache.Ticket ticket = cache.begin(route + "|", ignored -> { });
        cache.complete(ticket, "old", true);
    }
    @Test public void freshEntryAvoidsSecondRequest() {
        reads.read("profile", Json.args(), new Result<>());
        reads.network.answer("saved");
        Result<String> second = new Result<>();
        reads.read("profile", Json.args(), second);
        assertEquals(Arrays.asList("saved"), second.values);
        assertEquals(1, reads.network.calls);
        assertEquals(1, second.completions);
    }
    @Test public void staleEntryIsDeliveredBeforeRefresh() {
        reads.read("profile", Json.args(), new Result<>());
        reads.network.answer("old");
        clock.now = CachePolicy.PROFILE;
        Result<String> second = new Result<>();
        reads.read("profile", Json.args(), second);
        assertEquals(Arrays.asList("old"), second.values);
        assertEquals(2, reads.network.calls);
        reads.network.answer("new");
        assertEquals(Arrays.asList("old", "new"), second.values);
    }
    @Test public void forceRefreshIgnoresFreshness() {
        seed("profile");
        Result<String> result = new Result<>();
        result.force = true;
        reads.read("profile", Json.args(), result);
        assertEquals(Arrays.asList("old"), result.values);
        assertEquals(1, reads.network.calls);
    }
    @Test public void failedRefreshKeepsStoredValueAndCompletes() {
        seed("profile");
        clock.now = CachePolicy.PROFILE;
        Result<String> result = new Result<>();
        reads.read("profile", Json.args(), result);
        reads.network.failure.accept(new ApiError(0, "offline"));
        assertEquals("old", cache.get("profile|").value);
        assertEquals(Arrays.asList("old"), result.values);
        assertEquals("offline", result.error.message);
        assertEquals(1, result.completions);
    }
    @Test public void clearRemovesValuesAndSessionClearInvokesIt() {
        seed("profile");
        Session session = new Session();
        session.onClear(cache::clear);
        session.clear();
        assertNull(cache.get("profile|"));
    }
    @Test public void replyAfterClearIsNeitherStoredNorPublished() {
        Result<String> result = new Result<>();
        reads.read("profile", Json.args(), result);
        cache.clear();
        reads.network.answer("foreign");
        assertNull(cache.get("profile|"));
        assertTrue(result.values.isEmpty());
    }
    @Test public void replyAfterInvalidationIsPublishedButNotStored() {
        Result<String> result = new Result<>();
        reads.read("profile", Json.args(), result);
        cache.invalidate("profile");
        reads.network.answer("reply");
        assertNull(cache.get("profile|"));
        assertEquals(Arrays.asList("reply"), result.values);
        assertEquals(1, result.completions);
    }
    @Test public void identicalRequestsShareTransport() {
        Result<String> first = new Result<>(), second = new Result<>();
        reads.read("profile", Json.args("b", 2, "a", 1), first);
        reads.read("profile", Json.args("a", 1, "b", 2), second);
        assertEquals(1, reads.network.calls);
        reads.network.answer("same");
        assertEquals(Arrays.asList("same"), first.values);
        assertEquals(first.values, second.values);
    }
    @Test public void oldReplyCannotOverwriteNewGeneration() {
        reads.read("profile", Json.args(), new Result<>());
        Consumer<JSONObject> old = reads.network.success;
        cache.clear();
        reads.read("profile", Json.args(), new Result<>());
        reads.network.answer("new user");
        old.accept(Json.args("value", "old user"));
        assertEquals("new user", cache.get("profile|").value);
    }
    @Test public void unauthorizedResponseClearsAllEntries() {
        seed("card");
        Result<String> result = new Result<>();
        reads.read("profile", Json.args(), result);
        reads.network.failure.accept(new ApiError(401, "expired"));
        assertEquals(401, result.error.status);
        assertNull(cache.get("card|"));
    }
    @Test public void policiesMatchEndpointChangeFrequency() {
        assertEquals(CachePolicy.SESSION, CachePolicy.maxAge("doctors"));
        assertEquals(CachePolicy.SESSION, CachePolicy.maxAge("visit-options"));
        assertEquals(CachePolicy.SESSION, CachePolicy.maxAge("organization"));
        for (String route : Arrays.asList("profile", "card", "hospital-history")) assertEquals(600000, CachePolicy.maxAge(route));
        for (String route : Arrays.asList("orders", "appointments")) assertEquals(120000, CachePolicy.maxAge(route));
        for (String route : Arrays.asList("lab-options", "registry", "day", "wards", "inpatients", "hospital-doctors")) assertEquals(30000, CachePolicy.maxAge(route));
        assertEquals(0, CachePolicy.maxAge("slots"));
        assertEquals(0, CachePolicy.maxAge("audit"));
    }
    @Test public void zeroAgeAlwaysRequestsAgain() {
        reads.read("slots", Json.args(), new Result<>());
        reads.network.answer("old");
        Result<String> second = new Result<>();
        reads.read("slots", Json.args(), second);
        assertEquals(2, reads.network.calls);
        assertTrue(second.values.isEmpty());
        reads.network.answer("new");
        assertEquals(Arrays.asList("new"), second.values);
    }
    private AppointmentRepository appointments(Network network) {
        return new AppointmentRepository(null, cache) {
            @Override protected <T> void transport(String route, JSONObject args, Function<JSONObject,T> parse, Callback<T> callback) {
                network.send(parse, callback);
            }
        };
    }
    @Test public void bookInvalidatesRelatedRoutesOnly() {
        for (String route : Arrays.asList("appointments", "slots", "day", "registry", "profile")) seed(route);
        Network network = new Network();
        appointments(network).book(Doctor.fromJson(Json.args("work_id", 1)), null, Slot.fromJson(Json.args("starts_at", "2026-12-17T09:00:00Z")), null, "", new Result<>());
        network.success.accept(Json.args("data", Json.args("appointment_id", 3)));
        for (String route : Arrays.asList("appointments", "slots", "day", "registry")) assertNull(cache.get(route + "|"));
        assertNotNull(cache.get("profile|"));
    }
    @Test public void ambiguousBookFailureAlsoInvalidates() {
        seed("appointments");
        Network network = new Network();
        appointments(network).book(Doctor.fromJson(Json.args()), null, Slot.fromJson(Json.args()), null, "", new Result<>());
        network.failure.accept(new ApiError(0, "timeout"));
        assertNull(cache.get("appointments|"));
    }
    @Test public void visitFinishInvalidatesCardAndOrders() {
        for (String route : Arrays.asList("day", "appointments", "card", "orders", "organization")) seed(route);
        Network network = new Network();
        DoctorRepository repository = new DoctorRepository(null, cache) {
            @Override protected <T> void transport(String route, JSONObject args, Function<JSONObject,T> parse, Callback<T> callback) {
                network.send(parse, callback);
            }
        };
        repository.visitFinish(Appointment.fromJson(Json.args("appointment_id", 1)), "", "", "", "result", null, null, new Result<>());
        network.success.accept(Json.args());
        for (String route : Arrays.asList("day", "appointments", "card", "orders")) assertNull(cache.get(route + "|"));
        assertNotNull(cache.get("organization|"));
    }
}
