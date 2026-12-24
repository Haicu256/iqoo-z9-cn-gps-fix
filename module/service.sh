#!/system/bin/sh
# Khởi chạy tối ưu GNSS & GMS v0.2.0-beta Hybrid sau khi hệ thống boot hoàn tất

MODDIR="${0%/*}"
LOG="/data/adb/iqoo_z9_cn_gps_fix.log"
COMPANION_PKG="com.haicu256.iqooz9.gpsfix"
COMPANION_APK="$MODDIR/apk/Z9GpsFixCompanion.apk"

log() {
  printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >> "$LOG"
}

i=0
while [ "$(getprop sys.boot_completed)" != "1" ] && [ "$i" -lt 60 ]; do
  sleep 2
  i=$((i + 1))
done
sleep 5

: > "$LOG"
log "Khởi chạy iQOO Z9 CN GNSS & GMS Fix v0.2.0-beta Hybrid..."

if ! pm path "$COMPANION_PKG" 2>/dev/null | grep -q "^package:" && [ -f "$COMPANION_APK" ]; then
  pm install -r -g "$COMPANION_APK" >/dev/null 2>&1 || pm install -r "$COMPANION_APK" >/dev/null 2>&1 || true
  log "Đã tự cài đặt Z9GpsFixCompanion.apk"
fi

sh "$MODDIR/gps_ctl.sh" apply >> "$LOG" 2>&1 || true
sh "$MODDIR/gps_ctl.sh" status | grep -E '^(COMPANION_|NET_PROVIDER|FUSED_PROVIDER|CN_GMS_FLAG|SUPL_HOST|XTRA_|WHITELIST_COUNT)' >> "$LOG" 2>&1 || true
exit 0
