#!/usr/bin/env bash
set -euo pipefail

BASE="$(cd "$(dirname "$0")/.." && pwd)"
MOD="$BASE/module"
WORK="$BASE/tests/fixtures"

pass() { echo "[PASS] $*"; }
fail() { echo "[FAIL] $*" >&2; exit 1; }

echo "=== TEST 1: Shell syntax check (sh -n) ==="
for f in "$MOD/customize.sh" "$MOD/service.sh" "$MOD/action.sh" "$MOD/uninstall.sh" "$MOD/gps_ctl.sh" "$BASE/lsp_src/build_apk.sh" "$BASE/build.sh"; do
  [ -f "$f" ] || fail "Missing script: $f"
  sh -n "$f" || fail "sh -n failed on $f"
done
pass "All 7 shell scripts passed sh -n"

echo "=== TEST 2: No model lock / no /product/overlay mount check ==="
if grep -q "abort" "$MOD/customize.sh"; then
  fail "customize.sh must not abort/model-lock"
fi
if [ -d "$MOD/system/product" ]; then
  fail "module must not mount /system/product"
fi
pass "Zero model lock & zero /product mount risk"

echo "=== TEST 3: gps.conf surgical 7-line upgrade check ==="
GPS="$MOD/system/vendor/etc/gps.conf"
STOCK="$WORK/stock_gps.conf"
[ -f "$GPS" ] || fail "Missing $GPS"
grep -q '^XTRA_CA_PATH=/system/etc/security/cacerts$' "$GPS" || fail "XTRA_CA_PATH not fixed to Android cacerts"
grep -q '^SUPL_HOST=supl\.google\.com$' "$GPS" || fail "SUPL_HOST not set to supl.google.com"
grep -q '^SUPL_PORT=7275$' "$GPS" || fail "SUPL_PORT not set to 7275"
grep -q '^SUPL_MODE=3$' "$GPS" || fail "SUPL_MODE not set to 3"
grep -q '^LPP_PROFILE = 15$' "$GPS" || fail "LPP_PROFILE not set to 15"
grep -q '^A_GLONASS_POS_PROTOCOL_SELECT = 6$' "$GPS" || fail "A_GLONASS_POS_PROTOCOL_SELECT not set to 6"
grep -q '^XTRA_INTERVAL =86400$' "$GPS" || fail "XTRA_INTERVAL not set to 86400 (24h)"
grep -q '^SUPL_VER=0x20004$' "$GPS" || fail "SUPL_VER must remain 0x20004"
grep -q '^CAPABILITIES=0x17$' "$GPS" || fail "CAPABILITIES must remain 0x17"
grep -q '^NFW_CLIENT_SUPL = com\.vivo\.carrierlocation$' "$GPS" || fail "NFW_CLIENT_SUPL must remain preserved"
grep -q '^RF_LOSS_GPS = 0$' "$GPS" || fail "RF_LOSS_GPS must remain preserved"
DIFF_LINES=$( (diff -a -u "$STOCK" "$GPS" || true) | grep -E '^[+-][^+-]' | wc -l)
echo "gps.conf changed lines vs stock: $DIFF_LINES (expected 14: -7 stock, +7 upgraded)"
[ "$DIFF_LINES" -eq 14 ] || fail "Unexpected diff size in gps.conf ($DIFF_LINES != 14)"
pass "gps.conf matches stock V2361A byte-for-byte except exact 7 GNSS/XTRA/SUPL upgrades"

echo "=== TEST 4: WebUI JS syntax, 7-key & 5-language i18n parity ==="
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
python3 - "$MOD/webroot/index.html" "$MOD/gps_ctl.sh" "$TMP/webui.js" <<'PY'
import sys, re
html = open(sys.argv[1]).read()
ctl = open(sys.argv[2]).read()
m = re.search(r"<script>\s*(.*?)</script>", html, re.S)
assert m, "missing inline <script> in webroot/index.html"
js = m.group(1)
open(sys.argv[3], "w").write(js)
m_keys = re.search(r'^ALL_KEYS="([^"]+)"', ctl, re.M)
assert m_keys, "missing ALL_KEYS in gps_ctl.sh"
ctl_keys = set(m_keys.group(1).split())
ui_keys = re.findall(r'\{\s*key:\s*"([^"]+)"', js)
assert len(ui_keys) == len(set(ui_keys)), "Duplicate UI keys"
assert set(ui_keys) == ctl_keys, f"Key mismatch: only_ctl={ctl_keys - set(ui_keys)} only_ui={set(ui_keys) - ctl_keys}"
assert len(ctl_keys) == 7, f"Expected 7 keys, got {len(ctl_keys)}"
PY
if command -v node >/dev/null 2>&1; then
  node --check "$TMP/webui.js"
  node - "$TMP/webui.js" <<'NODE'
const fs = require("fs");
const vm = require("vm");
const src = fs.readFileSync(process.argv[2], "utf8");
const m = src.match(/const VER = [^;]+;\s*const FEATURE_META = \[[\s\S]*?\];\s*const I18N = (\{[\s\S]*?\n  \});/);
if (!m) throw new Error("Could not extract I18N object");
const ctx = {};
vm.runInNewContext(m[0] + "\nthis.I18N = I18N; this.FEATURE_META = FEATURE_META;", ctx);
const langs = ["vi", "en", "ru", "zh", "zh-TW"];
const got = Object.keys(ctx.I18N);
if (got.length !== langs.length || langs.some((l) => !ctx.I18N[l])) {
  throw new Error("Expected 5 languages, got: " + got.join(","));
}
const baseKeys = Object.keys(ctx.I18N.vi).filter((k) => k !== "features").sort();
const featKeys = ctx.FEATURE_META.map((x) => x.key).sort();
const fakeMeta = ctx.FEATURE_META.find((x) => x.key === "block_vivo_fake_gps");
if (!fakeMeta || fakeMeta.sr !== true) {
  throw new Error("block_vivo_fake_gps must have sr: true");
}
for (const l of langs) {
  const obj = ctx.I18N[l];
  const keys = Object.keys(obj).filter((k) => k !== "features").sort();
  if (JSON.stringify(keys) !== JSON.stringify(baseKeys)) {
    throw new Error(`UI key mismatch in ${l}`);
  }
  for (const k of keys) {
    if (typeof obj[k] !== "string" || !obj[k].trim()) {
      throw new Error(`Empty UI string ${l}.${k}`);
    }
  }
  const fkeys = Object.keys(obj.features || {}).sort();
  if (JSON.stringify(fkeys) !== JSON.stringify(featKeys)) {
    throw new Error(`Feature key mismatch in ${l}`);
  }
  for (const fk of fkeys) {
    const f = obj.features[fk];
    if (!f || !f.name || !f.name.trim() || !f.desc || !f.desc.trim()) {
      throw new Error(`Empty feature text ${l}.features.${fk}`);
    }
  }
}
NODE
fi
pass "WebUI JS syntax, 7-key & 5-language (vi/en/ru/zh/zh-TW) i18n parity verified"

echo "=== TEST 5: Mock runtime tests for gps_ctl.sh ==="
mkdir -p "$TMP/bin" "$TMP/sys" "$TMP/xtra"
printf 'xtra_last_download_status2147483647' > "$TMP/xtra/xtra.sqlite"

cat > "$TMP/bin/settings" <<'EOF'
#!/bin/sh
echo "SETTINGS $*" >> "$MOCK_LOG"
if [ "$1" = "get" ] && [ "$3" = "enable_gnss_raw_meas_full_tracking" ]; then
  echo "${MOCK_FT:-0}"
fi
EOF
cat > "$TMP/bin/pm" <<'EOF'
#!/bin/sh
echo "PM $*" >> "$MOCK_LOG"
if [ "$1" = "path" ]; then
  case "$2" in
    com.haicu256.iqooz9.gpsfix|com.google.android.gms|com.google.android.apps.maps|com.grabtaxi.driver2|com.grabtaxi.passenger|com.gsm.customer|xyz.be.customer|com.waze|com.strava|com.shopee.spx.vn.express)
      echo "package:/data/app/mock.apk"
      ;;
  esac
elif [ "$1" = "list" ] && [ "$2" = "features" ]; then
  echo "feature:android.hardware.location.gps"
fi
EOF
cat > "$TMP/bin/dumpsys" <<'EOF'
#!/bin/sh
echo "DUMPSYS $*" >> "$MOCK_LOG"
if [ "$1" = "location" ]; then
  cat <<'LOC'
  Location Providers:
    network provider:
      identity=10174/com.google.android.gms
    fused provider:
      identity=10174/com.google.android.gms
LOC
fi
EOF
cat > "$TMP/bin/cmd" <<'EOF'
#!/bin/sh
echo "CMD $*" >> "$MOCK_LOG"
if [ "$1" = "overlay" ] && [ "$2" = "list" ]; then
  echo "[x] com.android.shell:Z9GmsLocNetEn"
fi
EOF
cat > "$TMP/bin/getprop" <<'EOF'
#!/bin/sh
case "$1" in
  ro.product.model) echo "V2361A" ;;
  ro.vivo.os.build.display.id) echo "OriginOS 5" ;;
  *) echo "" ;;
esac
EOF
cat > "$TMP/bin/pkill" <<'EOF'
#!/bin/sh
echo "PKILL $*" >> "$MOCK_LOG"
EOF
cat > "$TMP/bin/pidof" <<'EOF'
#!/bin/sh
case "$1" in
  system_server) echo "${MOCK_SS_PID:-15997}" ;;
  xtra-daemon) echo "12634" ;;
  *) exit 1 ;;
esac
EOF
cat > "$TMP/bin/logcat" <<'EOF'
#!/bin/sh
if [ "${MOCK_LOGCAT_EMPTY:-0}" = "1" ]; then
  exit 0
fi
echo "I LSPosedFramework: [Z9GPS-v2] Active in android (hooks=15)"
EOF
chmod +x "$TMP/bin/"*

run_ctl() {
  PATH="$TMP/bin:$PATH" \
    Z9GPS_CONF="$TMP/gps.conf.cfg" \
    Z9GPS_SYS_CONF="$TMP/sys/z9gps.conf" \
    Z9GPS_ACTIVE_FILE="$TMP/sys/z9gps_active" \
    Z9GPS_VENDOR_GPS="$GPS" \
    Z9GPS_XTRA_DB="$TMP/xtra/xtra.sqlite" \
    MOCK_LOG="$TMP/ctl.log" \
    sh "$MOD/gps_ctl.sh" "$@"
}

: > "$TMP/ctl.log"
run_ctl apply | grep -q "OK:applied"
ST="$(run_ctl status)"
echo "$ST" | grep -q "FEAT_gms_nlp_fused=1"
echo "$ST" | grep -q "FEAT_block_vivo_fake_gps=1"
echo "$ST" | grep -q "FEAT_block_gps_power_kill=1"
echo "$ST" | grep -q "FEAT_lock_google_supl=1"
echo "$ST" | grep -q "FEAT_unlock_cn_gms_loc=1"
echo "$ST" | grep -q "FEAT_bg_nav_whitelist=1"
echo "$ST" | grep -q "FEAT_gnss_full_tracking=0"
echo "$ST" | grep -q "COMPANION_INSTALLED=1"
echo "$ST" | grep -q "COMPANION_LSP_ACTIVE=1"
echo "$ST" | grep -q "NET_PROVIDER=10174/com.google.android.gms"
echo "$ST" | grep -q "FUSED_PROVIDER=10174/com.google.android.gms"
echo "$ST" | grep -q "SUPL_HOST=supl.google.com"
echo "$ST" | grep -q "XTRA_CA_PATH=/system/etc/security/cacerts"

grep -q "SETTINGS put global z9gps_cfg_v2 " "$TMP/ctl.log"
grep -q "DUMPSYS deviceidle whitelist +com.grabtaxi.driver2" "$TMP/ctl.log"
grep -q "DUMPSYS deviceidle whitelist +com.gsm.customer" "$TMP/ctl.log"
grep -q "DUMPSYS deviceidle whitelist +com.waze" "$TMP/ctl.log"
grep -q "DUMPSYS deviceidle whitelist +com.strava" "$TMP/ctl.log"
grep -q "SETTINGS put global location_background_throttle_package_whitelist .*com.grabtaxi.driver2" "$TMP/ctl.log"
grep -q "CMD overlay disable --user 0 com.android.shell:Z9GmsLocNetEn" "$TMP/ctl.log"
[ -f "$TMP/sys/z9gps.conf" ]

# Test full_tracking toggle on/off
: > "$TMP/ctl.log"
run_ctl set gnss_full_tracking 1 | grep -q "OK:gnss_full_tracking=1"
grep -q "SETTINGS put global enable_gnss_raw_meas_full_tracking 1" "$TMP/ctl.log"
run_ctl set gnss_full_tracking 0 | grep -q "OK:gnss_full_tracking=0"
grep -q "SETTINGS put global enable_gnss_raw_meas_full_tracking 0" "$TMP/ctl.log"

# Test XTRA_STATUS accuracy: stale_err -> pending -> status105(ok) -> xtradownloadtime(ok) -> empty
printf 'xtra_last_download_status2147483647\n' > "$TMP/xtra/xtra.sqlite"
ST_X="$(run_ctl status)"
echo "$ST_X" | grep -q "XTRA_STATUS=stale_err" || fail "Expected XTRA_STATUS=stale_err"
printf 'xtra_modem_boot_time85294\n' > "$TMP/xtra/xtra.sqlite"
ST_X="$(run_ctl status)"
echo "$ST_X" | grep -q "XTRA_STATUS=pending" || fail "Expected XTRA_STATUS=pending when no xtradownloadtime/105"
printf 'xtra_periodic_last_download_status105\n' > "$TMP/xtra/xtra.sqlite"
ST_X="$(run_ctl status)"
echo "$ST_X" | grep -q "XTRA_STATUS=ok" || fail "Expected XTRA_STATUS=ok when QCC periodic 105 accepted"
printf 'xtradownloadtime1798000000\n' > "$TMP/xtra/xtra.sqlite"
ST_X="$(run_ctl status)"
echo "$ST_X" | grep -q "XTRA_STATUS=ok" || fail "Expected XTRA_STATUS=ok when xtradownloadtime present"

# Test PID-verified heartbeat (immune to logd crash / empty logcat)
printf 'pid=15997\nhooks=17\nts=1798000000000\n' > "$TMP/sys/z9gps_active"
ST_HB="$(MOCK_LOGCAT_EMPTY=1 MOCK_SS_PID=15997 run_ctl status)"
echo "$ST_HB" | grep -q "COMPANION_LSP_ACTIVE=1" || fail "Expected COMPANION_LSP_ACTIVE=1 from matching PID heartbeat"
echo "$ST_HB" | grep -q "COMPANION_HOOKS=17" || fail "Expected COMPANION_HOOKS=17 from heartbeat"
ST_STALE="$(MOCK_LOGCAT_EMPTY=1 MOCK_SS_PID=99999 run_ctl status)"
echo "$ST_STALE" | grep -q "COMPANION_LSP_ACTIVE=0" || fail "Expected COMPANION_LSP_ACTIVE=0 for stale PID heartbeat"

# Test reset_xtra clears broken xtra.sqlite & SIGKILLs (-9 -x) xtra-daemon so loc_launcher respawns it
: > "$TMP/ctl.log"
run_ctl reset_xtra | grep -q "OK:xtra_reset"
[ ! -f "$TMP/xtra/xtra.sqlite" ]
ST_X="$(run_ctl status)"
echo "$ST_X" | grep -q "XTRA_STATUS=empty" || fail "Expected XTRA_STATUS=empty after reset_xtra"
grep -q "PKILL -9 -x xtra-daemon" "$TMP/ctl.log" || fail "Expected SIGKILL (pkill -9 -x xtra-daemon)"

# Verify HookEntry targets live Vivo master switches (not dead VivoFusedGpsUtil#calculateLocation)
HOOK_JAVA="$BASE/lsp_src/java/com/haicu256/iqooz9/gpsfix/HookEntry.java"
grep -q 'VivoCoreLocationManager' "$HOOK_JAVA" || fail "HookEntry missing VivoCoreLocationManager"
grep -q 'VivoGpsStateMachine' "$HOOK_JAVA" || fail "HookEntry missing VivoGpsStateMachine"
if grep -q 'calculateLocation' "$HOOK_JAVA"; then
  fail "HookEntry must not hook dead VivoFusedGpsUtil#calculateLocation"
fi
if grep -q 'GPS_LOCK' "$HOOK_JAVA"; then
  fail "HookEntry should not override GPS_LOCK"
fi

# Verify ConfigStore avoids early-boot spin & international nav whitelist parity
CFG_JAVA="$BASE/lsp_src/java/com/haicu256/iqooz9/gpsfix/ConfigStore.java"
if grep -q '!sFlagMap\.isEmpty()' "$CFG_JAVA"; then
  fail "ConfigStore must cache empty early-boot fetches within CACHE_TTL_MS"
fi
for pkg in ru.yandex.yandexmaps ru.yandex.taxi ru.dublgis.dgismobile com.ubercab ee.mtakso.client; do
  grep -q "$pkg" "$MOD/gps_ctl.sh" || fail "gps_ctl.sh missing $pkg in NAV_CANDIDATES"
  grep -q "$pkg" "$MOD/uninstall.sh" || fail "uninstall.sh missing $pkg cleanup"
done

# Invalid key rejected
if run_ctl set bad_key 1 >/dev/null 2>&1; then
  fail "Invalid key should be rejected"
fi
pass "gps_ctl.sh runtime, whitelist, XTRA reset & sync verified"

echo "=== TEST 6: Companion APK, metadata & ZIP packaging check ==="
APK="$MOD/apk/Z9GpsFixCompanion.apk"
[ -f "$APK" ] || fail "Missing $APK"
unzip -l "$APK" | grep -q "classes.dex" || fail "APK missing classes.dex"
unzip -l "$APK" | grep -q "assets/xposed_init" || fail "APK missing assets/xposed_init"

PROP="$MOD/module.prop"
grep -q '^version=v0\.2\.0-beta$' "$PROP" || fail "version must be v0.2.0-beta"
grep -q '^versionCode=20$' "$PROP" || fail "versionCode must be 20"
grep -q '^updateJson=https://raw.githubusercontent.com/Haicu256/iqoo-z9-cn-gps-fix/main/update.json$' "$PROP" || fail "updateJson missing"
python3 -m json.tool "$BASE/update.json" >/dev/null || fail "update.json invalid"

bash "$BASE/build.sh" >/dev/null
ZIP="$BASE/dist/iQOO_Z9_CN_GNSS_GMS_Fix_v0.2.0-beta.zip"
[ -f "$ZIP" ] || fail "Missing built zip $ZIP"
unzip -l "$ZIP" | grep -q "apk/Z9GpsFixCompanion.apk" || fail "ZIP missing Companion APK"
unzip -l "$ZIP" | grep -q "webroot/index.html" || fail "ZIP missing WebUI"
unzip -l "$ZIP" | grep -q "gps_ctl.sh" || fail "ZIP missing gps_ctl.sh"
unzip -l "$ZIP" | grep -q "system/vendor/etc/gps.conf" || fail "ZIP missing gps.conf"
pass "Companion APK, metadata & v0.2.0-beta ZIP verified"

echo "=== ALL 6 v0.2.0-beta HYBRID GPS FIX TEST SUITES PASSED 100%! ==="
