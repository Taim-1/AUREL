package com.aurel.aurel.data;

import android.content.Context;
import android.content.SharedPreferences;

import org.json.JSONArray;
import org.json.JSONException;

import java.util.ArrayList;
import java.util.List;

/** Stores a bounded, private listening history on this device. */
public final class RecentStore {
    private static final String PREFS = "aurel_recent_v1";
    private static final String KEY = "uris";
    private static final int LIMIT = 50;
    private final SharedPreferences preferences;

    public RecentStore(Context context) {
        preferences = context.getApplicationContext()
                .getSharedPreferences(PREFS, Context.MODE_PRIVATE);
    }

    public synchronized void record(String uri) {
        if (uri == null || uri.trim().isEmpty()) return;
        List<String> values = read();
        values.remove(uri);
        values.add(0, uri);
        while (values.size() > LIMIT) values.remove(values.size() - 1);

        JSONArray json = new JSONArray();
        for (String value : values) json.put(value);
        preferences.edit().putString(KEY, json.toString()).apply();
    }

    public synchronized List<String> getRecentUris() {
        return read();
    }

    private List<String> read() {
        List<String> values = new ArrayList<>();
        String raw = preferences.getString(KEY, "[]");
        try {
            JSONArray json = new JSONArray(raw == null ? "[]" : raw);
            for (int i = 0; i < json.length(); i++) {
                String value = json.optString(i, "");
                if (!value.isEmpty() && !values.contains(value)) values.add(value);
                if (values.size() == LIMIT) break;
            }
        } catch (JSONException ignored) {
            // A corrupted history is treated as empty and can be rebuilt naturally.
        }
        return values;
    }
}
