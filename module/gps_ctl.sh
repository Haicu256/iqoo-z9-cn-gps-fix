#!/system/bin/sh
# iQOO Z9 CN GNSS & GMS Fix v0.2.0-beta Hybrid — Single-source-of-truth controller
# Zero daemon, zero /system/product mount, 100% reversible.

MODDIR="${0%/*}"
CONF="${Z9GPS_CONF:-/data/adb/iqoo_z9_cn_gps_fix.conf}"
SYS_CONF="${Z9GPS_SYS_CONF:-/data/system/z9gps.conf}"
ACTIVE_FILE="${Z9GPS_ACTIVE_FILE:-/data/system/z9gps_active}"
VENDOR_GPS="${Z9GPS_VENDOR_GPS:-/vendor/etc/gps.conf}"
XTRA_DB="${Z9GPS_XTRA_DB:-/data/vendor/location/xtra/xtra.sqlite}"
COMPANION_PKG="com.haicu256.iqooz9.gpsfix"
COMPANION_APK="$MODDIR/apk/Z9GpsFixCompanion.apk"

ALL_KEYS="gms_nlp_fused block_vivo_fake_gps block_gps_power_kill lock_google_supl unlock_cn_gms_loc bg_nav_whitelist gnss_full_tracking"
NAV_CANDIDATES="com.google.android.gms com.google.android.apps.maps com.waze com.grabtaxi.passenger com.grabtaxi.driver2 xyz.be.customer com.gsm.customer com.shopee.spx.vn.express com.ubercab ee.mtakso.client ru.yandex.yandexmaps ru.yandex.taxi ru.dublgis.dgismobile com.strava com.chartcross.gpstest"
LEGACY_RROS="Z9GmsLocNetEn Z9GmsLocNetPkg Z9GmsLocFusedEn Z9GmsLocFusedPkg Z9GmsLocGeoEn Z9GmsLocGeoPkg"

default_val_of() {
  case "$1" in
    gnss_full_tracking) echo "0" ;;
    *) echo "1" ;;
  esac
}

is_valid_key() {
  for _k in $ALL_KEYS; do
    [ "$_k" = "$1" ] && return 0
  done
  return 1
}

ensure_conf() {
  if [ ! -f "$CONF" ]; then
    mkdir -p "$(dirname "$CONF")" 2>/dev/null || true
    : > "$CONF"
    for _k in $ALL_KEYS; do
      echo "${_k}=$(default_val_of "$_k")" >> "$CONF"
    done
  else
    for _k in $ALL_KEYS; do
      if ! grep -q "^${_k}=" "$CONF" 2>/dev/null; then
        echo "${_k}=$(default_val_of "$_k")" >> "$CONF"
      fi
    done
  fi
}

get_conf() {
  ensure_conf
  _v="$(grep "^${1}=" "$CONF" 2>/dev/null | tail -n 1 | cut -d= -f2)"
  if [ "$_v" = "0" ] || [ "$_v" = "1" ]; then
    echo "$_v"
  else
    default_val_of "$1"
  fi
}

set_conf() {
  ensure_conf
  _tmp="${CONF}.tmp.$$"
  grep -v "^${1}=" "$CONF" 2>/dev/null > "$_tmp" || true
  echo "${1}=${2}" >> "$_tmp"
  mv "$_tmp" "$CONF"
}

sync_companion_conf() {
  ensure_conf
  _blob=""
  for _k in $ALL_KEYS; do
    _v="$(get_conf "$_k")"
    if [ -z "$_blob" ]; then
      _blob="${_k}=${_v}"
    else
      _blob="${_blob};${_k}=${_v}"
    fi
  done
  settings put global z9gps_cfg_v2 "$_blob" 2>/dev/null || true
  _sdir="$(dirname "$SYS_CONF")"
  if [ -d "$_sdir" ] && [ -w "$_sdir" ]; then
    _stmp="${SYS_CONF}.tmp.$$"
    cp "$CONF" "$_stmp" 2>/dev/null || true
    if [ -f "$_stmp" ]; then
      mv "$_stmp" "$SYS_CONF" 2>/dev/null || true
      chmod 0644 "$SYS_CONF" 2>/dev/null || true
      chown 1000:1000 "$SYS_CONF" 2>/dev/null || true
      chcon u:object_r:system_data_file:s0 "$SYS_CONF" 2>/dev/null || true
    fi
  fi
}

cleanup_legacy_rros() {
  _olist="$(cmd overlay list android 2>/dev/null || true)"
  for _n in $LEGACY_RROS; do
    if printf '%s\n' "$_olist" | grep -q "com.android.shell:${_n}"; then
      cmd overlay disable --user 0 "com.android.shell:${_n}" >/dev/null 2>&1 || true
    fi
  done
}

collect_installed_nav_pkgs() {
  _out=""
  for _p in $NAV_CANDIDATES; do
    if pm path "$_p" 2>/dev/null | grep -q "^package:"; then
      if [ -z "$_out" ]; then
        _out="$_p"
      else
        _out="${_out},${_p}"
      fi
    fi
  done
  echo "$_out"
}

apply_bg_nav_whitelist() {
  _val="$1"
  _csv="$(collect_installed_nav_pkgs)"
  if [ "$_val" = "1" ]; then
    for _p in $(printf '%s' "$_csv" | tr ',' ' '); do
      [ -z "$_p" ] && continue
      dumpsys deviceidle whitelist "+${_p}" >/dev/null 2>&1 || true
      cmd appops set "$_p" RUN_ANY_IN_BACKGROUND allow >/dev/null 2>&1 || true
    done
    if [ -n "$_csv" ]; then
      settings put global location_background_throttle_package_whitelist "$_csv" 2>/dev/null || true
    fi
  else
    for _p in $(printf '%s' "$_csv" | tr ',' ' '); do
      [ -z "$_p" ] && continue
      [ "$_p" = "com.google.android.gms" ] && continue
      dumpsys deviceidle whitelist "-${_p}" >/dev/null 2>&1 || true
      cmd appops set "$_p" RUN_ANY_IN_BACKGROUND default >/dev/null 2>&1 || true
    done
    settings put global location_background_throttle_package_whitelist "com.google.android.gms" 2>/dev/null || true
  fi
}

apply_one() {
  case "$1" in
    gnss_full_tracking)
      settings put global enable_gnss_raw_meas_full_tracking "$2" 2>/dev/null || true
      ;;
    bg_nav_whitelist)
      apply_bg_nav_whitelist "$2"
      ;;
  esac
}

restart_xtra_daemon() {
  # SIGKILL (-9) forces non-zero exit so Qualcomm loc_launcher respawns xtra-daemon.
  # SIGTERM causes Exit status 0 -> loc_launcher logs "Exit status 0. Not Restarting"!
  if pkill -9 -x xtra-daemon >/dev/null 2>&1; then
    sleep 1
  fi
  if ! pidof xtra-daemon >/dev/null 2>&1; then
    pkill -9 -x loc_launcher >/dev/null 2>&1 || true
  fi
}

auto_heal_xtra_if_broken() {
  if [ -f "$XTRA_DB" ]; then
    if grep -a -q "xtra_last_download_status2147483647" "$XTRA_DB" 2>/dev/null; then
      rm -f "$XTRA_DB" 2>/dev/null || true
      restart_xtra_daemon
    fi
  fi
}

reset_xtra_now() {
  rm -f "$XTRA_DB" 2>/dev/null || true
  restart_xtra_daemon
  echo "OK:xtra_reset"
}

check_companion_status() {
  if pm path "$COMPANION_PKG" 2>/dev/null | grep -q "^package:"; then
    echo "COMPANION_INSTALLED=1"
  else
    echo "COMPANION_INSTALLED=0"
  fi
  _active=0
  _hooks=0
  # Primary check: PID-verified heartbeat written by HookEntry in system_server
  # (100% immune to logd crashes & logcat ring rotation)
  if [ -f "$ACTIVE_FILE" ]; then
    _hb_pid="$(grep '^pid=' "$ACTIVE_FILE" 2>/dev/null | head -n 1 | cut -d= -f2)"
    _hb_hooks="$(grep '^hooks=' "$ACTIVE_FILE" 2>/dev/null | head -n 1 | cut -d= -f2)"
    _ss_pid="$(pidof system_server 2>/dev/null | awk '{print $1}')"
    if [ -n "$_hb_pid" ] && [ -n "$_ss_pid" ] && [ "$_hb_pid" = "$_ss_pid" ]; then
      _active=1
      _hooks="${_hb_hooks:-0}"
    fi
  fi
  if [ "$_active" = "0" ]; then
    for _lf in /data/adb/lspd/log/modules_*.log; do
      [ -f "$_lf" ] || continue
      if grep -q '\[Z9GPS-v2\] Active in android' "$_lf" 2>/dev/null; then
        _active=1
        break
      fi
    done
  fi
  if [ "$_active" = "0" ]; then
    if logcat -d -t 500 2>/dev/null | grep -q '\[Z9GPS-v2\] Active in android'; then
      _active=1
    fi
  fi
  echo "COMPANION_LSP_ACTIVE=${_active}"
  echo "COMPANION_HOOKS=${_hooks}"
}

cmd_name="${1:-status}"
case "$cmd_name" in
  status)
    ensure_conf
    echo "DEVICE_MODEL=$(getprop ro.product.model 2>/dev/null || echo unknown)"
    echo "OS_DISPLAY=$(getprop ro.vivo.os.build.display.id 2>/dev/null || echo OriginOS)"
    check_companion_status
    _loc_dump="$(dumpsys location 2>/dev/null || true)"
    _net="$(printf '%s\n' "$_loc_dump" | awk '/network provider:/{f=1} f && /identity=/{sub(/^.*identity=/,""); print $1; exit}')"
    _fused="$(printf '%s\n' "$_loc_dump" | awk '/fused provider:/{f=1} f && /identity=/{sub(/^.*identity=/,""); print $1; exit}')"
    echo "NET_PROVIDER=${_net:-unknown}"
    echo "FUSED_PROVIDER=${_fused:-unknown}"
    if pm list features 2>/dev/null | grep -q '^feature:cn\.google\.services$'; then
      echo "CN_GMS_FLAG=1"
    else
      echo "CN_GMS_FLAG=0"
    fi
    _supl_h="$(grep -E '^SUPL_HOST=' "$VENDOR_GPS" 2>/dev/null | head -n 1 | cut -d= -f2)"
    _xtra_ca="$(grep -E '^XTRA_CA_PATH=' "$VENDOR_GPS" 2>/dev/null | head -n 1 | cut -d= -f2)"
    _xtra_int="$(grep -E '^XTRA_INTERVAL' "$VENDOR_GPS" 2>/dev/null | head -n 1 | cut -d= -f2 | tr -d ' ')"
    echo "SUPL_HOST=${_supl_h:-unset}"
    echo "XTRA_CA_PATH=${_xtra_ca:-unset}"
    echo "XTRA_INTERVAL=${_xtra_int:-unset}"
    if [ -n "$_xtra_ca" ] && [ -d "$_xtra_ca" ]; then
      echo "XTRA_CA_OK=1"
    else
      echo "XTRA_CA_OK=0"
    fi
    if [ -f "$XTRA_DB" ]; then
      if grep -a -q "xtra_last_download_status2147483647" "$XTRA_DB" 2>/dev/null; then
        echo "XTRA_STATUS=stale_err"
      elif grep -a -qE "xtradownloadtime|xtra_periodic_last_download_status105" "$XTRA_DB" 2>/dev/null; then
        echo "XTRA_STATUS=ok"
      else
        echo "XTRA_STATUS=pending"
      fi
    else
      echo "XTRA_STATUS=empty"
    fi
    _nav_csv="$(collect_installed_nav_pkgs)"
    _nav_cnt=0
    if [ -n "$_nav_csv" ]; then
      _nav_cnt="$(printf '%s' "$_nav_csv" | tr ',' '\n' | grep -c '.')"
    fi
    echo "WHITELIST_COUNT=${_nav_cnt}"
    for _k in $ALL_KEYS; do
      echo "FEAT_${_k}=$(get_conf "$_k")"
    done
    ;;
  apply)
    ensure_conf
    settings put global assisted_gps_enabled 1 2>/dev/null || true
    settings put global wifi_scan_always_enabled 1 2>/dev/null || true
    settings put global ble_scan_always_enabled 1 2>/dev/null || true
    cleanup_legacy_rros
    for _k in $ALL_KEYS; do
      apply_one "$_k" "$(get_conf "$_k")"
    done
    auto_heal_xtra_if_broken
    sync_companion_conf
    echo "OK:applied"
    ;;
  set)
    _key="${2:-}"
    _val="${3:-}"
    is_valid_key "$_key" || { echo "ERR: invalid key $_key" >&2; exit 2; }
    [ "$_val" = "0" ] || [ "$_val" = "1" ] || { echo "ERR: invalid value $_val" >&2; exit 2; }
    set_conf "$_key" "$_val"
    apply_one "$_key" "$_val"
    sync_companion_conf
    echo "OK:${_key}=${_val}"
    ;;
  reset_xtra)
    reset_xtra_now
    ;;
  install_companion)
    if [ ! -f "$COMPANION_APK" ]; then
      echo "ERR: companion apk missing" >&2
      exit 4
    fi
    if pm install -r -g "$COMPANION_APK" >/dev/null 2>&1 || pm install -r "$COMPANION_APK" >/dev/null 2>&1; then
      sync_companion_conf
      echo "OK:companion_installed"
    else
      echo "ERR: pm install failed" >&2
      exit 5
    fi
    ;;
  reset)
    for _k in $ALL_KEYS; do
      _dv="$(default_val_of "$_k")"
      set_conf "$_k" "$_dv"
      apply_one "$_k" "$_dv"
    done
    sync_companion_conf
    echo "OK:reset"
    ;;
  *)
    echo "Usage: $0 {status|apply|set <key> <0|1>|reset_xtra|install_companion|reset}" >&2
    exit 1
    ;;
esac
exit 0
