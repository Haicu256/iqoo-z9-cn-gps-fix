#!/system/bin/sh
# Trình cài đặt module Tối ưu định vị GNSS & GMS v0.0.1-alpha (không khóa model, không chạm /product/overlay)

ui_print "=========================================="
ui_print "  Tối ưu định vị GNSS & GMS v0.0.1-alpha (V2361A)"
ui_print "=========================================="

MOD_DEV="$(getprop ro.product.model)"
MOD_SDK="$(getprop ro.build.version.sdk)"
ui_print "- Thiết bị: ${MOD_DEV:-Không rõ} (Android SDK ${MOD_SDK:-?})"

if [ -d "/product/priv-app/GmsCore" ] || [ -d "/system/priv-app/GmsCore" ] || [ -d "/system/priv-app/PrebuiltGmsCore" ] || [ -d "/product/priv-app/PrebuiltGmsCore" ]; then
  ui_print "- Phát hiện GmsCore hệ thống (đặc quyền): OK"
else
  ui_print "! Cảnh báo: Không thấy GmsCore trong priv-app; RRO có thể không nhận diện GMS."
fi

ui_print "- Thiết lập quyền & nhãn SELinux..."
set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/action.sh" 0 0 0755
set_perm "$MODPATH/uninstall.sh" 0 0 0755
set_perm "$MODPATH/system/vendor/etc/gps.conf" 0 0 0644 u:object_r:vendor_configs_file:s0

ui_print "- Tạo sẵn Fabricated RRO gốc Android (an toàn, không đụng /product/overlay)..."
cmd overlay fabricate --target android --name Z9GmsLocNetEn android:bool/config_enableNetworkLocationOverlay 0x12 0x0 >/dev/null 2>&1 || true
cmd overlay fabricate --target android --name Z9GmsLocNetPkg android:string/config_networkLocationProviderPackageName 0x03 com.google.android.gms >/dev/null 2>&1 || true
cmd overlay fabricate --target android --name Z9GmsLocFusedEn android:bool/config_enableFusedLocationOverlay 0x12 0x0 >/dev/null 2>&1 || true
cmd overlay fabricate --target android --name Z9GmsLocFusedPkg android:string/config_fusedLocationProviderPackageName 0x03 com.google.android.gms >/dev/null 2>&1 || true
cmd overlay fabricate --target android --name Z9GmsLocGeoEn android:bool/config_enableGeocoderOverlay 0x12 0x0 >/dev/null 2>&1 || true
cmd overlay fabricate --target android --name Z9GmsLocGeoPkg android:string/config_geocoderProviderPackageName 0x03 com.google.android.gms >/dev/null 2>&1 || true
for n in Z9GmsLocNetEn Z9GmsLocNetPkg Z9GmsLocFusedEn Z9GmsLocFusedPkg Z9GmsLocGeoEn Z9GmsLocGeoPkg; do
  cmd overlay enable --user 0 "com.android.shell:$n" >/dev/null 2>&1 || true
done

ui_print "- Đã cài xong v0.0.1-alpha (BẢN TEST):"
ui_print "  1. Fabricated RRO: Network/Fused/Geocoder -> com.google.android.gms"
ui_print "  2. /vendor/etc/gps.conf: SUPL_HOST=supl.google.com:7275"
ui_print "  3. Tắt GNSS Duty Cycling (bám vệ tinh liên tục)"
ui_print "- Hãy Soft Reboot trong SukiSU để LocationManager gắn sang GMS!"
