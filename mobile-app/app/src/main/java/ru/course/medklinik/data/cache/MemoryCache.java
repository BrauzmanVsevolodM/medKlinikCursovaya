package ru.course.medklinik.data.cache;

import java.time.Clock;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.function.Consumer;

public final class MemoryCache {
    public static final class Entry {
        public final Object value;
        public final long loadedAt;
        private Entry(Object value, long loadedAt) {
            this.value = value;
            this.loadedAt = loadedAt;
        }
    }
    public static final class Ticket {
        private final String key;
        private final long generation, revision;
        private final List<Consumer<Object>> listeners = new ArrayList<>();
        private Ticket(String key, long generation, long revision) {
            this.key = key;
            this.generation = generation;
            this.revision = revision;
        }
    }
    private final Clock clock;
    private final Map<String, Entry> values = new HashMap<>();
    private final Map<String, Long> revisions = new HashMap<>();
    private final Map<String, Ticket> pending = new HashMap<>();
    private long generation;
    public MemoryCache(Clock clock) {
        this.clock = clock;
    }
    public synchronized Entry get(String key) {
        return values.get(key);
    }
    public synchronized boolean fresh(Entry entry, long maxAge) {
        return entry != null && maxAge > 0 && (maxAge == Long.MAX_VALUE || clock.millis() - entry.loadedAt < maxAge);
    }
    public synchronized long generation() {
        return generation;
    }
    public synchronized boolean current(long expected) {
        return generation == expected;
    }
    public synchronized Ticket begin(String key, Consumer<Object> listener) {
        Ticket ticket = pending.get(key);
        if (ticket != null) {
            ticket.listeners.add(listener);
            return null;
        }
        ticket = new Ticket(key, generation, revisions.getOrDefault(key, 0L));
        ticket.listeners.add(listener);
        pending.put(key, ticket);
        return ticket;
    }
    public synchronized void complete(Ticket ticket, Object value, boolean success) {
        if (ticket.generation != generation) return;
        if (pending.get(ticket.key) == ticket) {
            pending.remove(ticket.key);
            if (success) values.put(ticket.key, new Entry(value, clock.millis()));
        }
        for (Consumer<Object> listener : new ArrayList<>(ticket.listeners)) {
            if (ticket.generation != generation) break;
            listener.accept(value);
        }
    }
    public synchronized void invalidate(String... routes) {
        Set<String> keys = new HashSet<>(values.keySet());
        keys.addAll(pending.keySet());
        for (String key : keys) for (String route : routes) if (key.startsWith(route + "|")) {
            values.remove(key);
            pending.remove(key);
            revisions.put(key, revisions.getOrDefault(key, 0L) + 1);
            break;
        }
    }
    public synchronized void clear() {
        generation++;
        values.clear();
        pending.clear();
        revisions.clear();
    }
}
