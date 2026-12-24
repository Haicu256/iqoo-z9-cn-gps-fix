package com.haicu256.iqooz9.gpsfix;

import android.content.ContentResolver;
import android.content.Context;
import android.os.SystemClock;
import android.provider.Settings;
import java.io.BufferedReader;
import java.io.File;
import java.io.FileReader;
import java.lang.reflect.Method;
import java.util.Collections;
import java.util.HashMap;
import java.util.Map;

/**
 * Zero-SELinux configuration reader for Z9 GPS Fix v0.2.0-beta Companion.
 * Reads live flags from Settings.Global ("z9gps_cfg_v2") with early-boot
 * fallback to /data/system/z9gps.conf before SettingsProvider is ready.
 */
public final class ConfigStore {
    public static final String GLOBAL_CFG_KEY = "z9gps_cfg_v2";
    private static final String SYSTEM_CONF_FALLBACK = "/data/system/z9gps.conf";
    private static final long CACHE_TTL_MS = 3000L;

    private static volatile long sLastFetchMs = 0L;
    private static volatile Map<String, String> sFlagMap = Collections.emptyMap();

    private ConfigStore() {}

    public static ContentResolver getResolver() {
        try {
            Class<?> at = Class.forName("android.app.ActivityThread");
            Method curApp = at.getDeclaredMethod("currentApplication");
            Object app = curApp.invoke(null);
            if (app instanceof Context) {
                ContentResolver cr = ((Context) app).getContentResolver();
                if (cr != null) return cr;
            }
            Method curAt = at.getDeclaredMethod("currentActivityThread");
            Object thread = curAt.invoke(null);
            if (thread != null) {
                Method getSysCtx = at.getDeclaredMethod("getSystemContext");
                Object sysCtx = getSysCtx.invoke(thread);
                if (sysCtx instanceof Context) {
                    return ((Context) sysCtx).getContentResolver();
                }
            }
        } catch (Throwable ignored) {}
        return null;
    }

    private static void refreshIfNeeded() {
        long now = SystemClock.uptimeMillis();
        if (sLastFetchMs != 0L && now - sLastFetchMs < CACHE_TTL_MS) {
            return;
        }
        String raw = null;
        ContentResolver cr = getResolver();
        if (cr != null) {
            try {
                raw = Settings.Global.getString(cr, GLOBAL_CFG_KEY);
            } catch (Throwable ignored) {}
        }
        if (raw == null || raw.isEmpty()) {
            raw = readFileQuietly(SYSTEM_CONF_FALLBACK);
        }
        if (raw != null && !raw.isEmpty()) {
            Map<String, String> parsed = new HashMap<String, String>();
            String[] lines = raw.split("[\r\n;]+");
            for (int i = 0; i < lines.length; i++) {
                String line = lines[i].trim();
                if (line.isEmpty() || line.startsWith("#")) continue;
                int eq = line.indexOf('=');
                if (eq > 0) {
                    parsed.put(line.substring(0, eq).trim(), line.substring(eq + 1).trim());
                }
            }
            if (!parsed.isEmpty()) {
                sFlagMap = parsed;
            }
        }
        sLastFetchMs = now;
    }

    private static String readFileQuietly(String path) {
        File f = new File(path);
        if (!f.exists() || !f.canRead()) return null;
        BufferedReader br = null;
        try {
            br = new BufferedReader(new FileReader(f));
            StringBuilder sb = new StringBuilder();
            String line;
            while ((line = br.readLine()) != null) {
                sb.append(line).append('\n');
            }
            return sb.toString();
        } catch (Throwable ignored) {
            return null;
        } finally {
            if (br != null) {
                try { br.close(); } catch (Throwable ignored) {}
            }
        }
    }

    public static boolean isEnabled(String key, boolean defaultVal) {
        refreshIfNeeded();
        String v = sFlagMap.get(key);
        if (v == null) return defaultVal;
        return "1".equals(v) || "true".equalsIgnoreCase(v);
    }
}
