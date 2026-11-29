# Tối ưu định vị GNSS & GMS — iQOO Z9 CN (`V2361A`) · `v0.0.1-alpha`

> [!WARNING]
> **BẢN TEST (ALPHA) — chưa được kiểm chứng ngoài trời.** Module mới chỉ được kiểm tra "chạy có lỗi không" (không crash, không `avc: denied`, không lỗi log) trên 1 máy `V2361A`. **Chưa có số liệu so sánh độ chính xác định vị trước/sau.** Dùng thử tự chịu trách nhiệm; gỡ module là khôi phục lại như cũ.

Module KernelSU / SukiSU (Magic Mount) cho **vivo iQOO Z9 China (`V2361A` · Snapdragon 7 Gen 3 `SM7550` · OriginOS 5 / Android 15)**. Không khóa model khi flash, không chạy daemon nền, không sửa phân vùng hệ thống.

---

## Module làm gì

| # | Hạng mục | Cách làm | Trạng thái |
|---|----------|----------|-----------|
| 1 | **Tắt GNSS Duty Cycling** | `settings put global enable_gnss_raw_meas_full_tracking 1` lúc khởi động (cộng `assisted_gps_enabled`, `wifi_scan_always_enabled`, `ble_scan_always_enabled` = 1) | Đã xác nhận giá trị được đặt; **hiệu quả thực tế chưa đo** |
| 2 | **A-GPS SUPL Google** | Mount `/vendor/etc/gps.conf` giống bản gốc `V2361A`, chỉ bật 2 dòng `SUPL_HOST=supl.google.com` và `SUPL_PORT=7275` (diff đúng 4 dòng so với bản gốc) | Đã xác nhận mount; **hiệu quả thực tế chưa đo** |
| 3 | **Fabricated RRO** (`cmd overlay fabricate`, 6 overlay `com.android.shell:Z9GmsLoc*`) | Thử đặt Network / Fused / Geocoder → `com.google.android.gms` | Overlay bật `6/6`, `Geocoder` đổi được. **`Network` và `Fused` provider KHÔNG đổi được trên OriginOS 5** (vẫn là `com.vivo.multinlp` / `com.android.location.fused`) — xem mục Hạn chế |
| 4 | **Miễn ngủ Doze** | Thêm Google Maps, Grab, Be vào whitelist pin nếu đã cài | Hoạt động |

Phần cứng: máy chỉ có ăng-ten **đơn tần** (GPS `L1`, BeiDou `B1C/B1I`, GLONASS `G1`, Galileo `E1`, QZSS `L1`), không có `L5` — module **không thể** khắc phục giới hạn này.

## Hạn chế đã biết (đọc trước khi cài)

- **Chưa chứng minh cải thiện độ chính xác.** Các mục 1, 2 là cấu hình chuẩn Android/Qualcomm; cần test thực tế ngoài trời.
- **Network Provider hệ thống vẫn là `com.vivo.multinlp`.** OriginOS 5 không nhận RRO cho `config_networkLocationProviderPackageName`. Muốn đổi phải hook `system_server` bằng LSPosed (rủi ro cao hơn, **module này không làm**). Google Maps, Grab... vốn gọi thẳng Google Play Services nên ít bị ảnh hưởng.
- SUPL trong `gps.conf` có thể bị `CarrierConfig` của nhà mạng ghi đè.
- Không nên bấm **Soft Reboot** liên tục ngay sau khi cài; chờ máy lên hẳn (~30 giây).

## Cài đặt

1. Tải `iQOO_Z9_CN_GNSS_GMS_Fix_v0.0.1-alpha.zip` ở mục **[Releases](../../releases)** (đánh dấu *Pre-release*).
2. SukiSU / KernelSU → **Mô-đun** → **Cài đặt** → chọn ZIP.
3. **Soft Reboot** (hoặc khởi động lại), chờ ~30 giây.
4. Bấm nút **Action** của module để xem trạng thái (số RRO đang bật, Network/Fused provider, Full Tracking, SUPL).

Nhật ký: `/data/adb/iqoo_z9_cn_gps_fix.log`.

## Gỡ cài đặt

Gỡ module trong trình quản lý rồi khởi động lại. `uninstall.sh` tự tắt 6 Fabricated RRO, đặt lại `enable_gnss_raw_meas_full_tracking=0` và xóa nhật ký.

## Cập nhật tự động

`module.prop` có `updateJson`, trỏ tới [`update.json`](update.json) trên nhánh `main`. Khi `versionCode` trong `update.json` cao hơn bản đang cài, SukiSU / KernelSU hiện nút **Cập nhật**.

## Kiểm thử & tự đóng gói

```bash
bash tests/run_tests.sh
bash build.sh
```

`tests/fixtures/stock_gps.conf` là `/vendor/etc/gps.conf` gốc của `V2361A`, dùng để chứng minh bản mount chỉ khác đúng 2 dòng SUPL.
