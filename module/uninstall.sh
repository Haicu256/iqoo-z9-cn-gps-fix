#!/system/bin/sh
# Khôi phục toàn bộ cài đặt mặc định khi gỡ module v0.2.0-beta

for n in Z9GmsLocNetEn Z9GmsLocNetPkg Z9GmsLocFusedEn Z9GmsLocFusedPkg Z9GmsLocGeoEn Z9GmsLocGeoPkg; do
  cmd overlay disable --user 0 "com.android.shell:$n" >/dev/null 2>&1 || true
done
for p in com.google.android.apps.maps com.waze com.grabtaxi.passenger com.grabtaxi.driver2 xyz.be.customer com.gsm.customer com.shopee.spx.vn.express com.ubercab ee.mtakso.client ru.yandex.yandexmaps ru.yandex.taxi ru.dublgis.dgismobile com.strava com.chartcross.gpstest; do
  dumpsys deviceidle whitelist "-${p}" >/dev/null 2>&1 || true
  cmd appops set "$p" RUN_ANY_IN_BACKGROUND default >/dev/null 2>&1 || true
done
settings put global enable_gnss_raw_meas_full_tracking 0 2>/dev/null || true
settings delete global z9gps_cfg_v2 2>/dev/null || true
settings put global location_background_throttle_package_whitelist "com.google.android.gms" 2>/dev/null || true
pm uninstall com.haicu256.iqooz9.gpsfix >/dev/null 2>&1 || true
rm -f /data/adb/iqoo_z9_cn_gps_fix.conf /data/adb/iqoo_z9_cn_gps_fix.log /data/system/z9gps.conf /data/system/z9gps_active 2>/dev/null || true
exit 0
