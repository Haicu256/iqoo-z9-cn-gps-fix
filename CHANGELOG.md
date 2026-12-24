# Changelog

## v0.2.0-beta (Hybrid — KernelSU + Companion LSPosed APK)
- **Đổi thật sự Network, Fused & Geocoder Provider sang `com.google.android.gms`**: hook `VivoCurrentUserServiceSupplierImpl` (thay thế hoàn toàn 6 Fabricated RRO không có tác dụng trên OriginOS 5 và tự dọn RRO cũ).
- **Chặn nhảy/trôi vị trí từ ROM nội địa**: tắt trực tiếp công tắc gốc `VivoCoreLocationManager` (`isFakeLocationSupported`, `isFusedLocationSupported`) & `VivoGpsStateMachine` (`mSupportFusedGps`), kết hợp chặn `VivoFakeGpsProvider` và `VivoGpsPowerMonitor` / `VivoNlpPowerMonitor`.
- **Sửa lỗi XTRA & A-GPS tầng Vendor (`/vendor/etc/gps.conf`)**: sửa `XTRA_CA_PATH=/system/etc/security/cacerts`, hạ `XTRA_INTERVAL=86400` (24h), bật `SUPL_MODE=3`, `LPP_PROFILE=15`, `A_GLONASS_POS_PROTOCOL_SELECT=6`, tự làm sạch `xtra.sqlite` khi phát hiện lỗi `2147483647`, báo chính xác trạng thái `XTRA_STATUS` (`ok` / `pending` / `stale_err` / `empty`), và khóa cấu hình trong `VivoGnssConfiguration` / `GnssConfiguration`.
- **Mở khóa Google Location Accuracy & Chống siết nền**: gỡ cờ `cn.google.services` trong `SystemConfig`, tự thêm Google Maps / Waze / Grab / Grab Driver / Be / Xanh SM / SPX / Strava vào Doze & `location_background_throttle_package_whitelist` (và khôi phục sạch trong `uninstall.sh`).
- **WebUI chẩn đoán trực tiếp đa ngôn ngữ (5 ngôn ngữ)**: hỗ trợ **Tiếng Việt, English, Русский, 简体中文, 繁體中文** (tự nhận ngôn ngữ hệ thống + nút chuyển ngôn ngữ lưu `localStorage`), 7 công tắc độc lập (`gnss_full_tracking` mặc định TẮT để tiết kiệm pin) + nút Reset cache XTRA.

## v0.0.1-alpha
- Bản thử nghiệm đầu tiên (chỉ mount `gps.conf` 2 dòng SUPL + 6 Fabricated RRO + bật cứng `full_tracking`).
