# Nhật ký thay đổi

## v0.0.1-alpha (versionCode 1) — BẢN TEST
- Bản đầu tiên, **chưa kiểm chứng ngoài trời**.
- Bật `enable_gnss_raw_meas_full_tracking=1` (tắt GNSS Duty Cycling) khi khởi động.
- Mount `/vendor/etc/gps.conf` giống bản gốc V2361A, chỉ mở 2 dòng `SUPL_HOST=supl.google.com` và `SUPL_PORT=7275`.
- 6 Fabricated RRO (`com.android.shell:Z9GmsLoc*`) thử chuyển Network/Fused/Geocoder sang `com.google.android.gms`.
- Thêm Google Maps / Grab / Be vào whitelist Doze nếu đã cài.
- Nút Action hiện trạng thái; gỡ module tự khôi phục.
