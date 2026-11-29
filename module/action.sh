#!/system/bin/sh
# Kiểm tra nhanh trạng thái thực tế của module trong SukiSU / KernelSU Manager

echo "=========================================="
echo "  TRẠNG THÁI TỐI ƯU ĐỊNH VỊ GNSS & GMS"
echo "=========================================="

# 1. Trạng thái 6 Fabricated RRO
ACTIVE_CNT="$(cmd overlay list android 2>/dev/null | grep -c '\[x\] com.android.shell:Z9GmsLoc')"
echo "1. Fabricated RRO:   ${ACTIVE_CNT}/6 đang hoạt động"

# 2. Provider thực tế hệ thống đang gắn
NET_ID="$(dumpsys location 2>/dev/null | awk '/network provider:/{f=1} f && /identity=/{print $1; exit}')"
FUSED_ID="$(dumpsys location 2>/dev/null | awk '/fused provider:/{f=1} f && /identity=/{print $1; exit}')"
GEO_CFG="$(cmd overlay lookup android android:string/config_geocoderProviderPackageName 2>/dev/null)"
echo "2. Network Provider: ${NET_ID:-không rõ}"
echo "3. Fused Provider:   ${FUSED_ID:-không rõ}"
echo "4. Geocoder Config:  ${GEO_CFG:-không rõ}"

# 3. GNSS Full Tracking
FT="$(settings get global enable_gnss_raw_meas_full_tracking 2>/dev/null)"
if [ "$FT" = "1" ]; then
  echo "5. Bám vệ tinh liên tục (tắt Duty Cycling): ĐANG BẬT (1)"
else
  echo "5. Bám vệ tinh liên tục (tắt Duty Cycling): ĐANG TẮT (${FT:-0})"
fi

# 4. SUPL trong /vendor/etc/gps.conf
SUPL_H="$(grep -E '^SUPL_HOST=' /vendor/etc/gps.conf 2>/dev/null | head -n 1)"
SUPL_P="$(grep -E '^SUPL_PORT=' /vendor/etc/gps.conf 2>/dev/null | head -n 1)"
echo "6. A-GPS SUPL:       ${SUPL_H:-chưa đặt} / ${SUPL_P:-chưa đặt}"

echo "=========================================="
exit 0
