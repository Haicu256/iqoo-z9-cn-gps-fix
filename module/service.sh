#!/system/bin/sh
# Áp dụng tối ưu GNSS & Fabricated RRO một lần sau khi hệ thống khởi động xong

LOG="/data/adb/iqoo_z9_cn_gps_fix.log"

log() {
  printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >> "$LOG"
}

# Đợi Android khởi động hoàn tất (tối đa 120 giây)
i=0
while [ "$(getprop sys.boot_completed)" != "1" ] && [ "$i" -lt 60 ]; do
  sleep 2
  i=$((i + 1))
done
sleep 5

: > "$LOG"
log "Khởi chạy áp dụng tối ưu GNSS & GMS v0.0.1-alpha..."

# 1. Tắt GNSS Duty Cycling (bám vệ tinh liên tục khi mở định vị ngoài trời)
settings put global enable_gnss_raw_meas_full_tracking 1 2>/dev/null
settings put global assisted_gps_enabled 1 2>/dev/null
settings put global wifi_scan_always_enabled 1 2>/dev/null
settings put global ble_scan_always_enabled 1 2>/dev/null
log "GNSS full_tracking=$(settings get global enable_gnss_raw_meas_full_tracking 2>/dev/null), agps=$(settings get global assisted_gps_enabled 2>/dev/null)"

# 2. Đảm bảo 6 Fabricated RRO chuyển Network/Fused/Geocoder sang GMS luôn tồn tại & bật
ensure_frro() {
  name="$1"
  res="$2"
  tid="$3"
  val="$4"
  if ! cmd overlay list android 2>/dev/null | grep -q "com.android.shell:${name}"; then
    cmd overlay fabricate --target android --name "$name" "$res" "$tid" "$val" >/dev/null 2>&1 || true
  fi
  if ! cmd overlay list android 2>/dev/null | grep -q "\[x\] com.android.shell:${name}"; then
    cmd overlay enable --user 0 "com.android.shell:${name}" >/dev/null 2>&1 || true
  fi
}

ensure_frro Z9GmsLocNetEn android:bool/config_enableNetworkLocationOverlay 0x12 0x0
ensure_frro Z9GmsLocNetPkg android:string/config_networkLocationProviderPackageName 0x03 com.google.android.gms
ensure_frro Z9GmsLocFusedEn android:bool/config_enableFusedLocationOverlay 0x12 0x0
ensure_frro Z9GmsLocFusedPkg android:string/config_fusedLocationProviderPackageName 0x03 com.google.android.gms
ensure_frro Z9GmsLocGeoEn android:bool/config_enableGeocoderOverlay 0x12 0x0
ensure_frro Z9GmsLocGeoPkg android:string/config_geocoderProviderPackageName 0x03 com.google.android.gms

# 3. Miễn ngủ Doze cho các app bản đồ/đặt xe phổ biến nếu có cài
for pkg in com.google.android.apps.maps com.grabtaxi.passenger xyz.be.customer; do
  if pm path "$pkg" >/dev/null 2>&1; then
    dumpsys deviceidle whitelist +"$pkg" >/dev/null 2>&1 || true
    log "Đã thêm whitelist pin: $pkg"
  fi
done

# 4. Ghi nhận kết quả thực tế
NET_ID="$(dumpsys location 2>/dev/null | awk '/network provider:/{f=1} f && /identity=/{print $1; exit}')"
FUSED_ID="$(dumpsys location 2>/dev/null | awk '/fused provider:/{f=1} f && /identity=/{print $1; exit}')"
GEO_CFG="$(cmd overlay lookup android android:string/config_geocoderProviderPackageName 2>/dev/null)"
SUPL_H="$(grep -E '^SUPL_HOST=' /vendor/etc/gps.conf 2>/dev/null | head -n 1)"
log "Kết quả: ${NET_ID:-net=?} | ${FUSED_ID:-fused=?} | geo=${GEO_CFG} | ${SUPL_H:-SUPL_HOST=chưa_thấy}"
exit 0
