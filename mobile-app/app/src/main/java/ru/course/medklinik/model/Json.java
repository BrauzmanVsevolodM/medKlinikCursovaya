package ru.course.medklinik.model;

import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

public final class Json {
    private Json() {
    }
    public static String text(JSONObject o, String key) {
        return o == null || o.isNull(key) ? "" : o.optString(key, "");
    }
    public static Long id(JSONObject o, String key) {
        return o == null || o.isNull(key) ? null : o.optLong(key);
    }
    public static JSONObject object(JSONObject o, String key) {
        JSONObject x = o.optJSONObject(key);
        return x == null ? new JSONObject() : x;
    }
    public static <T> List<T> list(JSONObject o, String key, java.util.function.Function<JSONObject, T> parse) {
        List<T> result = new ArrayList<>();
        JSONArray a = o.optJSONArray(key);
        if (a != null) for (int i = 0; i < a.length(); i++) if (a.optJSONObject(i) != null) result.add(parse.apply(a.optJSONObject(i)));
        return Collections.unmodifiableList(result);
    }
    public static JSONObject args(Object... pairs) {
        JSONObject o = new JSONObject();
        try {
            for (int i = 0; i < pairs.length; i += 2) o.put((String)pairs[i], pairs[i+1] == null ? JSONObject.NULL : pairs[i+1]);
        }
        catch (JSONException e) {
            throw new IllegalArgumentException(e);
        }
        return o;
    }
}
