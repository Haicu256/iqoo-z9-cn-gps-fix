package com.haicu256.iqooz9.gpsfix;

import android.content.Intent;
import android.os.Process;
import android.util.ArrayMap;
import de.robv.android.xposed.IXposedHookLoadPackage;
import de.robv.android.xposed.XC_MethodHook;
import de.robv.android.xposed.XposedBridge;
import de.robv.android.xposed.XposedHelpers;
import de.robv.android.xposed.callbacks.XC_LoadPackage;
import java.io.File;
import java.io.FileOutputStream;
import java.lang.reflect.Constructor;
import java.lang.reflect.Field;
import java.lang.reflect.Method;
import java.nio.charset.StandardCharsets;
import java.util.Properties;

/**
 * iQOO Z9 CN GNSS & GMS Fix v0.2.0-beta Companion (LSPosed, scope: android / system_server).
 *
 * Targets empirically verified OriginOS 5 (Android 15) CN-ROM software bottlenecks:
 * 1. gms_nlp_fused: Flips VivoCurrentUserServiceSupplierImpl to bind Network, Fused & Geocoder
 *    providers to com.google.android.gms instead of com.vivo.multinlp (Baidu/AMap) & AOSP stub.
 * 2. block_vivo_fake_gps: Disables Vivo's official Fake/Fused GPS master switches
 *    (VivoCoreLocationManager#isFakeLocationSupported, isFusedLocationSupported and
 *    VivoGpsStateMachine#mSupportFusedGps) and blocks VivoFakeGpsProvider from injecting
 *    stale/CN NLP points into real GNSS fixes.
 * 3. block_gps_power_kill: Prevents VivoGpsPowerMonitor & VivoNlpPowerMonitor from killing active
 *    GNSS/NLP sessions when screen is off or briefly stationary.
 * 4. lock_google_supl: Pins SUPL_HOST=supl.google.com:7275, SUPL_MODE=3, LPP_PROFILE=15,
 *    A_GLONASS_POS_PROTOCOL_SELECT=6 after Vivo ABE & CarrierConfig loads (countering VN carrier
 *    configs that reset A_GLONASS_POS_PROTOCOL_SELECT to 0).
 * 5. unlock_cn_gms_loc: Strips cn.google.services & services_updater in SystemConfig so GMS
 *    enables Google Location Accuracy, Timeline, and full background Fused Location.
 */
public final class HookEntry implements IXposedHookLoadPackage {
    public static final String TAG = "[Z9GPS-v2] ";
    private static final String GMS_PKG = "com.google.android.gms";
    private static final String FEAT_CN_GMS = "cn.google.services";
    private static final String FEAT_SERVICES_UPDATER = "com.google.android.feature.services_updater";
    private static final String HEARTBEAT_PATH = "/data/system/z9gps_active";

    @Override
    public void handleLoadPackage(XC_LoadPackage.LoadPackageParam lpparam) {
        if (lpparam == null || !"android".equals(lpparam.packageName)) return;
        if (!"android".equals(lpparam.processName)) return;

        ClassLoader cl = lpparam.classLoader;
        int count = 0;

        // 1. Force Network, Fused & Geocoder providers to com.google.android.gms via Vivo's own GMS path
        count += hookAll(cl, "com.android.server.servicewatcher.VivoCurrentUserServiceSupplierImpl",
                "checkShouldBindGms", new ForceBindGmsFlagHook());
        count += hookAll(cl, "com.android.server.servicewatcher.VivoCurrentUserServiceSupplierImpl",
                "updateNlpIntent", new ForceBindGmsIntentHook());

        // 2. Disable Vivo Fake GPS & Fused GPS via Vivo's own master switches + block VivoFakeGpsProvider
        count += hookAll(cl, "com.android.server.location.gnss.VivoFakeGpsProvider",
                "reportFakeGpsLocation", new BlockFakeGpsHook());
        count += hookAll(cl, "com.android.server.location.gnss.VivoFakeGpsProvider",
                "onStartNavigating", new BlockFakeGpsHook());
        count += hookAll(cl, "com.android.server.location.gnss.VivoFakeGpsProvider",
                "registerNlpListner", new BlockFakeGpsHook());
        DisableCoreFakeFusedHook coreSwitchHook = new DisableCoreFakeFusedHook();
        count += hookConstructors(cl, "com.android.server.location.gnss.VivoCoreLocationManager",
                coreSwitchHook);
        count += hookAll(cl, "com.android.server.location.gnss.VivoCoreLocationManager",
                "parseFakeGpsConfig", coreSwitchHook);
        count += hookAll(cl, "com.android.server.location.gnss.VivoCoreLocationManager",
                "parseFusedGpsConfig", coreSwitchHook);
        DisableGpsStateFusedHook stateSwitchHook = new DisableGpsStateFusedHook();
        count += hookConstructors(cl, "com.android.server.location.gnss.VivoGpsStateMachine",
                stateSwitchHook);
        count += hookAll(cl, "com.android.server.location.gnss.VivoGpsStateMachine",
                "onFusedGpsConfigChanged", stateSwitchHook);

        // 3. Prevent VivoGpsPowerMonitor & VivoNlpPowerMonitor from killing GPS/NLP during navigation
        count += hookAll(cl, "com.android.server.location.gnss.VivoGpsPowerMonitor",
                "entryPowerSaveMode", new BlockGpsPowerKillHook());
        count += hookAll(cl, "com.android.server.location.gnss.VivoGpsPowerMonitor",
                "resistStartGps", new AllowStartGpsHook());
        count += hookAll(cl, "com.android.server.location.VivoNlpPowerMonitor",
                "startNlpPowerMonitor", new BlockGpsPowerKillHook());

        // 4. Pin Google SUPL / LPP 5G / A-GLONASS after Vivo ABE cloud & CarrierConfig property loads
        count += hookAll(cl, "com.android.server.location.gnss.VivoGnssConfiguration",
                "loadGnssPropertiesFromAbe", new PinAbePropertiesHook());
        count += hookAll(cl, "com.android.server.location.gnss.GnssConfiguration",
                "loadPropertiesFromCarrierConfig", new PinCarrierPropertiesHook());

        // 5. Remove cn.google.services restriction so GMS unlocks Google Location Accuracy & Timeline
        count += hookAll(cl, "com.android.server.SystemConfig",
                "addFeature", new UnlockCnGmsAddFeatureHook());
        count += hookAll(cl, "com.android.server.SystemConfig",
                "getAvailableFeatures", new UnlockCnGmsGetFeaturesHook());

        writeHeartbeat(count);
        XposedBridge.log(TAG + "Active in android (hooks=" + count + ")");
    }

    private static void writeHeartbeat(int hookCount) {
        FileOutputStream fos = null;
        try {
            File tmp = new File(HEARTBEAT_PATH + ".tmp");
            File dst = new File(HEARTBEAT_PATH);
            String payload = "pid=" + Process.myPid()
                    + "\nhooks=" + hookCount
                    + "\nts=" + System.currentTimeMillis() + "\n";
            fos = new FileOutputStream(tmp);
            fos.write(payload.getBytes(StandardCharsets.UTF_8));
            fos.getFD().sync();
            fos.close();
            fos = null;
            tmp.setReadable(true, false);
            if (!tmp.renameTo(dst)) {
                fos = new FileOutputStream(dst);
                fos.write(payload.getBytes(StandardCharsets.UTF_8));
                fos.close();
                fos = null;
                dst.setReadable(true, false);
                tmp.delete();
            }
        } catch (Throwable ignored) {
        } finally {
            if (fos != null) {
                try { fos.close(); } catch (Throwable ignored) {}
            }
        }
    }

    private static int hookAll(ClassLoader cl, String className, String methodName, XC_MethodHook cb) {
        Class<?> cls = XposedHelpers.findClassIfExists(className, cl);
        if (cls == null) {
            XposedBridge.log(TAG + "SKIP class not found: " + className);
            return 0;
        }
        int n = 0;
        try {
            Method[] methods = cls.getDeclaredMethods();
            for (int i = 0; i < methods.length; i++) {
                if (methodName.equals(methods[i].getName())) {
                    XposedBridge.hookMethod(methods[i], cb);
                    n++;
                }
            }
        } catch (Throwable t) {
            XposedBridge.log(TAG + "ERR hook " + className + "#" + methodName + ": " + t);
        }
        return n;
    }

    private static int hookConstructors(ClassLoader cl, String className, XC_MethodHook cb) {
        Class<?> cls = XposedHelpers.findClassIfExists(className, cl);
        if (cls == null) {
            XposedBridge.log(TAG + "SKIP class not found: " + className);
            return 0;
        }
        int n = 0;
        try {
            Constructor<?>[] ctors = cls.getDeclaredConstructors();
            for (int i = 0; i < ctors.length; i++) {
                XposedBridge.hookMethod(ctors[i], cb);
                n++;
            }
        } catch (Throwable t) {
            XposedBridge.log(TAG + "ERR hook " + className + "#<init>: " + t);
        }
        return n;
    }

    private static boolean hasGmsPackage(Object supplier) {
        if (supplier == null) return false;
        try {
            Object ok = XposedHelpers.callMethod(supplier, "checkPackageExists", GMS_PKG);
            return Boolean.TRUE.equals(ok);
        } catch (Throwable ignored) {
            return false;
        }
    }

    private static void applyPinnedGnssProps(Properties props) {
        if (props == null) return;
        props.setProperty("SUPL_HOST", "supl.google.com");
        props.setProperty("SUPL_PORT", "7275");
        props.setProperty("SUPL_MODE", "3");
        props.setProperty("LPP_PROFILE", "15");
        props.setProperty("A_GLONASS_POS_PROTOCOL_SELECT", "6");
    }

    private static final class ForceBindGmsFlagHook extends XC_MethodHook {
        @Override
        protected void afterHookedMethod(MethodHookParam param) {
            if (!ConfigStore.isEnabled("gms_nlp_fused", true)) return;
            if (param.thisObject == null) return;
            if (!hasGmsPackage(param.thisObject)) return;
            try {
                XposedHelpers.setBooleanField(param.thisObject, "mShouldBindGms", true);
            } catch (Throwable ignored) {}
        }
    }

    private static final class ForceBindGmsIntentHook extends XC_MethodHook {
        @Override
        protected void afterHookedMethod(MethodHookParam param) {
            if (!ConfigStore.isEnabled("gms_nlp_fused", true)) return;
            if (param.thisObject == null || param.args == null || param.args.length < 1) return;
            if (!(param.args[0] instanceof Intent)) return;
            if (!hasGmsPackage(param.thisObject)) return;
            Intent intent = (Intent) param.args[0];
            String action = intent.getAction();
            if (action == null) return;
            if (action.contains("NetworkLocationProvider")
                    || action.contains("FusedLocationProvider")
                    || action.contains("GeocodeProvider")) {
                intent.setPackage(GMS_PKG);
            }
        }
    }

    private static final class BlockFakeGpsHook extends XC_MethodHook {
        @Override
        protected void beforeHookedMethod(MethodHookParam param) {
            if (ConfigStore.isEnabled("block_vivo_fake_gps", true)) {
                param.setResult(null);
            }
        }
    }

    private static final class DisableCoreFakeFusedHook extends XC_MethodHook {
        @Override
        protected void afterHookedMethod(MethodHookParam param) {
            if (!ConfigStore.isEnabled("block_vivo_fake_gps", true)) return;
            if (param.thisObject == null) return;
            try {
                XposedHelpers.setBooleanField(param.thisObject, "isFakeLocationSupported", false);
            } catch (Throwable ignored) {}
            try {
                XposedHelpers.setBooleanField(param.thisObject, "isFusedLocationSupported", false);
            } catch (Throwable ignored) {}
        }
    }

    private static final class DisableGpsStateFusedHook extends XC_MethodHook {
        @Override
        protected void afterHookedMethod(MethodHookParam param) {
            if (!ConfigStore.isEnabled("block_vivo_fake_gps", true)) return;
            if (param.thisObject == null) return;
            try {
                XposedHelpers.setBooleanField(param.thisObject, "mSupportFusedGps", false);
            } catch (Throwable ignored) {}
        }
    }

    private static final class BlockGpsPowerKillHook extends XC_MethodHook {
        @Override
        protected void beforeHookedMethod(MethodHookParam param) {
            if (ConfigStore.isEnabled("block_gps_power_kill", true)) {
                param.setResult(null);
            }
        }
    }

    private static final class AllowStartGpsHook extends XC_MethodHook {
        @Override
        protected void beforeHookedMethod(MethodHookParam param) {
            if (ConfigStore.isEnabled("block_gps_power_kill", true)) {
                param.setResult(Boolean.FALSE);
            }
        }
    }

    private static final class PinAbePropertiesHook extends XC_MethodHook {
        @Override
        protected void afterHookedMethod(MethodHookParam param) {
            if (!ConfigStore.isEnabled("lock_google_supl", true)) return;
            if (param.args != null && param.args.length >= 1 && param.args[0] instanceof Properties) {
                applyPinnedGnssProps((Properties) param.args[0]);
            }
        }
    }

    private static final class PinCarrierPropertiesHook extends XC_MethodHook {
        private static volatile Field sPropsField;

        @Override
        protected void afterHookedMethod(MethodHookParam param) {
            if (!ConfigStore.isEnabled("lock_google_supl", true)) return;
            if (param.thisObject == null) return;
            try {
                Field f = sPropsField;
                if (f == null) {
                    f = param.thisObject.getClass().getDeclaredField("mProperties");
                    f.setAccessible(true);
                    sPropsField = f;
                }
                Object obj = f.get(param.thisObject);
                if (obj instanceof Properties) {
                    applyPinnedGnssProps((Properties) obj);
                }
            } catch (Throwable ignored) {}
        }
    }

    private static final class UnlockCnGmsAddFeatureHook extends XC_MethodHook {
        @Override
        protected void beforeHookedMethod(MethodHookParam param) {
            if (!ConfigStore.isEnabled("unlock_cn_gms_loc", true)) return;
            if (param.args != null && param.args.length > 0 && param.args[0] instanceof String) {
                String name = (String) param.args[0];
                if (FEAT_CN_GMS.equals(name) || FEAT_SERVICES_UPDATER.equals(name)) {
                    param.setResult(null);
                }
            }
        }
    }

    private static final class UnlockCnGmsGetFeaturesHook extends XC_MethodHook {
        @Override
        protected void afterHookedMethod(MethodHookParam param) {
            if (!ConfigStore.isEnabled("unlock_cn_gms_loc", true)) return;
            Object res = param.getResult();
            if (res instanceof ArrayMap) {
                try {
                    ArrayMap<?, ?> map = (ArrayMap<?, ?>) res;
                    map.remove(FEAT_CN_GMS);
                    map.remove(FEAT_SERVICES_UPDATER);
                } catch (Throwable ignored) {}
            }
        }
    }
}
