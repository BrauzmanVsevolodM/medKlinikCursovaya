package ru.course.medklinik.data.repository;

import java.time.Clock;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.function.Function;
import org.json.JSONObject;
import ru.course.medklinik.data.cache.CachePolicy;
import ru.course.medklinik.data.cache.MemoryCache;
import ru.course.medklinik.data.remote.ApiError;
import ru.course.medklinik.data.remote.ClinicApi;

public abstract class Repository {
    protected final ClinicApi api;
    protected final MemoryCache cache;
    protected Repository(ClinicApi api) {
        this(api, new MemoryCache(Clock.systemUTC()));
    }
    protected Repository(ClinicApi api, MemoryCache cache) {
        this.api = api;
        this.cache = cache;
    }
    private String key(String route, JSONObject args) {
        List<String> names = new ArrayList<>();
        java.util.Iterator<String> iterator = args.keys();
        while (iterator.hasNext()) names.add(iterator.next());
        Collections.sort(names);
        StringBuilder key = new StringBuilder(route).append('|');
        for (String name : names) {
            String value = String.valueOf(args.opt(name));
            key.append(name.length()).append(':').append(name).append(value.length()).append(':').append(value);
        }
        return key.toString();
    }
    protected <T> void request(String route, JSONObject args, Function<JSONObject, T> parse, Callback<T> callback) {
        long maxAge = CachePolicy.maxAge(route);
        if (maxAge >= 0) {
            get(key(route, args), maxAge, callback.forceRefresh(), route, args, parse, callback);
            return;
        }
        long generation = cache.generation();
        transport(route, args, parse, new Callback<T>() {
            public void onSuccess(T value) {
                if (!cache.current(generation)) return;
                cache.invalidate(CachePolicy.affected(route));
                callback.onSuccess(value);
                callback.onComplete();
            }
            public void onError(ApiError error) {
                if (!cache.current(generation)) return;
                if (error.status == 0) cache.invalidate(CachePolicy.affected(route));
                if (error.status == 401) cache.clear();
                callback.onError(error);
                callback.onComplete();
            }
        });
    }
    protected <T> void get(String key, long maxAge, boolean forceRefresh, String route, JSONObject args,
            Function<JSONObject, T> parse, Callback<T> callback) {
        MemoryCache.Entry entry = cache.get(key);
        if (entry != null && maxAge > 0) {
            @SuppressWarnings("unchecked") T value = (T) entry.value;
            callback.onSuccess(value);
            if (!forceRefresh && cache.fresh(entry, maxAge)) {
                callback.onComplete();
                return;
            }
        }
        MemoryCache.Ticket ticket = cache.begin(key, result -> {
            if (result instanceof ApiError) callback.onError((ApiError) result);
            else {
                @SuppressWarnings("unchecked") T value = (T) result;
                callback.onSuccess(value);
            }
            callback.onComplete();
        });
        if (ticket == null) return;
        transport(route, args, parse, new Callback<T>() {
            public void onSuccess(T value) {
                cache.complete(ticket, value, true);
            }
            public void onError(ApiError error) {
                cache.complete(ticket, error, false);
                if (error.status == 401) cache.clear();
            }
        });
    }
    protected <T> void transport(String route, JSONObject args, Function<JSONObject, T> parse, Callback<T> callback) {
        api.post(route, args, response -> {
            final T data;
            try {
                data = parse.apply(response);
            }
            catch (RuntimeException e) {
                callback.onError(new ApiError(0, "Некорректный ответ сервера"));
                return;
            }
            callback.onSuccess(data);
        }, (status, message) -> callback.onError(new ApiError(status, message)));
    }
}
