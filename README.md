# Tối ưu định vị GNSS & GMS — iQOO Z9 CN (`V2361A`) · `v0.2.0-beta`

Module **Hybrid (KernelSU / SukiSU / APatch + Companion LSPosed APK, chỉ 1 phạm vi `android`)** dành cho **vivo iQOO Z9 China (`V2361A` · Snapdragon 7 Gen 3 · OriginOS 5 / Android 15)** sử dụng ngoài lãnh thổ Trung Quốc (Việt Nam / Quốc tế).

> **Trạng thái BETA:** Đã kiểm chứng tĩnh, bytecode framework và chạy thử mock/live script trên `V2361A`; vẫn cần đo thực tế ngoài trời (cold-start TTFF, bám làn, chạy nền dài) trước khi chốt `v1.0.0`.

Không chạy daemon nền, không khóa model khi flash, không mount `/system/product`, hoàn tác 100% khi gỡ.

---

## Giải quyết tận gốc 5 điểm nghẽn phần mềm trên OriginOS 5 CN

| # | Nguyên nhân gốc trên OriginOS 5 CN | Cách xử lý trong `v0.2.0-beta` |
|---|---|---|
| 1 | `VivoCurrentUserServiceSupplierImpl` ép `Network`, `Fused` và `Geocoder` về `com.vivo.multinlp` (Baidu + AMap) & AOSP stub (CSDL Wi-Fi/Cell ngoài Trung Quốc rất kém) | Companion hook `checkShouldBindGms` & `updateNlpIntent` kích hoạt đường dẫn GMS có sẵn của Vivo → chuyển sạch **cả 3 provider sang `com.google.android.gms`** |
| 2 | `VivoCoreLocationManager`, `VivoGpsStateMachine` & `VivoFakeGpsProvider` tự bơm/trộn tọa độ Baidu/AMap giả làm GPS khi sóng yếu (gây nhảy chấm xanh / trôi vị trí) | Tắt thẳng công tắc gốc `isFakeLocationSupported`, `isFusedLocationSupported`, `mSupportFusedGps` và chặn `VivoFakeGpsProvider` (`reportFakeGpsLocation`, `onStartNavigating`, `registerNlpListner`) |
| 3 | `VivoGpsPowerMonitor` & `VivoNlpPowerMonitor` tự cắt GPS/NLP khi tắt màn hình hoặc tạm đứng yên | Chặn `entryPowerSaveMode`, `resistStartGps=false`, `startNlpPowerMonitor` |
| 4 | `/vendor/etc/gps.conf` gốc đặt sai `XTRA_CA_PATH=/usr/lib/ssl-1.1/certs` (không tồn tại trên Android), `XTRA_INTERVAL=259200` (3 ngày), `A_GLONASS=0`, `LPP_PROFILE=2` + Vivo ABE / CarrierConfig ghi đè | Vá đúng 7 dòng trên nền `gps.conf` gốc (giữ nguyên 100% `RF_LOSS_*`, `NFW_CLIENT_*`, `SUPL_VER=0x20004`), tự dọn `xtra.sqlite` lỗi `2147483647`, và khóa `SUPL_HOST=supl.google.com:7275` / `SUPL_MODE=3` / `LPP_PROFILE=15` / `A_GLONASS_POS_PROTOCOL_SELECT=6` trong `VivoGnssConfiguration` & `GnssConfiguration` |
| 5 | Cờ `cn.google.services` khóa Google Location Accuracy / Timeline + siết nền 10 phút (`location_background_throttle`) cho app bản đồ/chạy xe | Gỡ `cn.google.services` trong `SystemConfig` + tự thêm Google Maps, Waze, Grab, Grab Driver, Be, Xanh SM, SPX, Strava vào Doze & `location_background_throttle_package_whitelist` |

*Giới hạn phần cứng:* iQOO Z9 CN dùng ăng-ten **đơn tần L1** (`GPS L1`, `BDS B1C/B1I`, `GLO G1`, `GAL E1`, `QZSS L1`), không có băng tần kép `L5`. Modem `V2361A` đã có sẵn MBN chính hãng cho 4 nhà mạng VN (`Viettel`, `Mobifone`, `Vinaphone`, `Vietnamobile`) nên module **không can thiệp EFS/MCFG**.

---

## WebUI 5 ngôn ngữ

WebUI chẩn đoán trực tiếp tự nhận ngôn ngữ hệ thống và cho phép đổi nhanh giữa 5 ngôn ngữ:
- **Tiếng Việt (`vi`)** · **English (`en`)** · **Русский (`ru`)** · **简体中文 (`zh`)** · **繁體中文 (`zh-TW`)**

## Cài đặt

1. Cài file `iQOO_Z9_CN_GNSS_GMS_Fix_v0.2.0-beta.zip` trong **SukiSU / KernelSU / APatch** (tự cài kèm `Z9GpsFixCompanion.apk`).
2. Mở **LSPosed** → bật **`iQOO Z9 GNSS & GMS Companion`** → giữ nguyên **1 phạm vi đề xuất duy nhất (`System Framework / android`)**.
3. **Soft Reboot** (Temp Root) hoặc khởi động lại máy.
4. Mở **WebUI** (hoặc bấm **Action**) để xem chẩn đoán trực tiếp (`Network/Fused = com.google.android.gms`, `XTRA CA OK`, `SUPL = supl.google.com`, `GMS Global`).

## Tự build & Kiểm thử

```bash
bash lsp_src/build_apk.sh
bash tests/run_tests.sh
```
