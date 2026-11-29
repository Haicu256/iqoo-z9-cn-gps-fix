#!/system/bin/sh
# Khôi phục toàn bộ cài đặt mặc định khi gỡ module

for n in Z9GmsLocNetEn Z9GmsLocNetPkg Z9GmsLocFusedEn Z9GmsLocFusedPkg Z9GmsLocGeoEn Z9GmsLocGeoPkg; do
  cmd overlay disable --user 0 "com.android.shell:$n" >/dev/null 2>&1 || true
done
settings put global enable_gnss_raw_meas_full_tracking 0 2>/dev/null || true
rm -f /data/adb/iqoo_z9_cn_gps_fix.log 2>/dev/null || true
exit 0
