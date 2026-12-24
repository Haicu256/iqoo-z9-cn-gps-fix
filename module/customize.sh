#!/system/bin/sh
# Trình cài đặt iQOO Z9 CN GNSS & GMS Fix v0.2.0-beta Hybrid (KernelSU + Companion LSPosed APK)

ui_print "=============================================="
ui_print "  iQOO Z9 CN GNSS & GMS Fix v0.2.0-beta"
ui_print "=============================================="

MOD_DEV="$(getprop ro.product.model)"
MOD_SDK="$(getprop ro.build.version.sdk)"
ui_print "- Thiết bị: ${MOD_DEV:-Không rõ} (Android SDK ${MOD_SDK:-?})"

if [ -d "/product/priv-app/GmsCore" ] || [ -d "/system/priv-app/GmsCore" ] || [ -d "/system/priv-app/PrebuiltGmsCore" ] || [ -d "/product/priv-app/PrebuiltGmsCore" ]; then
  ui_print "- Phát hiện GmsCore hệ thống (priv-app): OK"
else
  ui_print "! Cảnh báo: Không thấy GmsCore trong priv-app; cần cài GMS để chuyển Network/Fused Provider."
fi

ui_print "- Thiết lập quyền & nhãn SELinux..."
set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/gps_ctl.sh" 0 0 0755
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/action.sh" 0 0 0755
set_perm "$MODPATH/uninstall.sh" 0 0 0755
set_perm "$MODPATH/system/vendor/etc/gps.conf" 0 0 0644 u:object_r:vendor_configs_file:s0

ui_print "- Cài đặt Companion APK (phạm vi LSPosed: chỉ 1 mục 'android')..."
if [ -f "$MODPATH/apk/Z9GpsFixCompanion.apk" ]; then
  if pm install -r -g "$MODPATH/apk/Z9GpsFixCompanion.apk" >/dev/null 2>&1 || pm install -r "$MODPATH/apk/Z9GpsFixCompanion.apk" >/dev/null 2>&1; then
    ui_print "  -> Đã cài Z9GpsFixCompanion.apk thành công!"
  else
    ui_print "  ! Chưa cài được tự động (sẽ thử lại lúc khởi động hoặc bấm trong WebUI)."
  fi
fi

sh "$MODPATH/gps_ctl.sh" apply >/dev/null 2>&1 || true

ui_print "- Hoàn tất v0.2.0-beta Hybrid:"
ui_print "  1. /vendor/etc/gps.conf: XTRA_CA_PATH=/system/etc/security/cacerts, XTRA 24h, SUPL Google, LPP 5G, A-GLONASS"
ui_print "  2. Companion LSPosed: chuyển Network/Fused/Geocoder -> GMS, chặn VivoFakeGps & GpsPowerMonitor, gỡ cn.google.services"
ui_print "  3. Miễn Doze & background throttle cho toàn bộ app bản đồ/gọi xe/giao hàng"
ui_print "- Mở LSPosed -> bật 'iQOO Z9 GNSS & GMS Companion' (phạm vi: System Framework / android) -> Soft Reboot!"
