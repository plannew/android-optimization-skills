# QUY TRÌNH CHUẨN (SOP) CHẨN ĐOÁN & TỐI ƯU HÓA ANDROID AN TOÀN QUA ADB
> **Phiên bản:** 1.0 (Đúc kết thực chiến từ Google Pixel 7a & Motorola Moto G Stylus 5G 2024)
> **Công cụ cốt lõi:** ADB + Skill `universal-android-debloater-next-generation` (UAD-ng) + Ruleset `cyb3rl00m/prune-debloater` (`tools/rules/`)

---

## 0. NGUYÊN TẮC VÀNG (BẮT BUỘC TUÂN THỦ)
1. **Không xóa mù (Measure First, Cut Later):** Giai đoạn 1 luôn là **100% Read-only**. Mọi đề xuất tắt/khóa gói phải đi kèm bằng chứng tiêu thụ thực tế (MB RSS/PSS, % CPU, số lần Wakeup/Alarm, mAh).
2. **Cô lập Workspace & Khóa Serial:** Mỗi thiết bị phải tạo 1 thư mục riêng tại `<ANDROID_WORKSPACE>\<TEN_MAY>\` và luôn chỉ định rõ `adb -s <SERIAL>` trong mọi câu lệnh.
3. **Khôi phục được 100% (Reversible):**
   - Bắt buộc tạo file `rollback_<ten_may>.bat` trước khi chạy bất kỳ lệnh sửa đổi nào.
   - Trên máy **Non-root**: Ưu tiên tuyệt đối `pm disable-user --user 0 <pkg>` cho gói hệ thống (sạch service, không lỗi OTA). Chỉ dùng `pm uninstall --user 0` cho app rác bên thứ 3 cài thêm hoặc khi gói hệ thống báo lỗi `Cannot disable` mà thực sự gây hại.
4. **Quản trị bộ nhớ tri thức:** Lưu kết quả tóm tắt có cấu trúc vào **Engram**; KHÔNG lập chỉ mục các thư mục chứa file dump/log thô vào **Graphify** để tránh nhiễu đồ thị chung.

---

## 1. HỒ SƠ ĐẦU VÀO KHI CẮM MÁY MỚI (PROMPT KÍCH HOẠT NHANH)
Khi cắm thiết bị mới, người dùng chỉ cần nhắn cho Antigravity:
> *"Áp dụng file `docs/SOP_TOI_UU_ANDROID_CHUAN.md` cho thiết bị mới đang cắm ADB. Vai trò máy: [Máy chính / Máy phụ giải trí / TV Box]. SIM sử dụng: [Viettel / Vina / iTel / Không SIM - Có cần 5G không]. Tính năng KHÔNG dùng: [AI, Cử chỉ, Chia sẻ màn hình...]. App cần nhận thông báo/cuộc gọi tức thì: [Zalo, Messenger, Camera...]. Hãy chạy Giai đoạn 1 (Read-only) và lập báo cáo chờ duyệt!"*

---

## 2. DANH SÁCH RÀO CHẮN AN TOÀN (BẪY LỖI CẤM ĐỤNG)
Dù UAD-ng hay Prune gắn nhãn `Recommended`, **TUYỆT ĐỐI KHÔNG DISABLE** các nhóm sau:

### A. Hạ tầng Sóng, VoLTE/VoWiFi & Nhà mạng Việt Nam (Viettel, Vinaphone/iTel, MobiFone)
- **Google Tensor / Samsung Exynos (Shannon Modem):** `com.shannon.imsservice`, `com.shannon.rcsservice`, `com.google.android.grilservice` (gắn với VoWiFi `qns`).
- **Qualcomm Snapdragon:** `org.codeaurora.ims`, `vendor.qti.imsrcs`, `com.qualcomm.qti.telephonyservice`, `com.qualcomm.qcrilmsgtunnel`, `com.qualcomm.qti.uceShimService`.
- **eSIM, NFC & Cốt lõi:** `*euicc*`, `*nfc*`, `carrierconfig`, `telephony`, `com.android.hbmsvmanager` (độ sáng màn hình), `*permissioncontroller*`.

### B. Bẫy đặc thù theo Hãng (OEM Traps)
- **Google Pixel (Android 15/16+):**
  - Giữ `com.google.android.turboadapter` (tránh lỗi biểu đồ Pin trong Settings) và `com.google.SSRestartDetector` (chống kernel panic khi treo nhẹ modem).
  - Nếu người dùng không xài Now Playing / Live Translate / Call Screen: Được phép disable `com.google.android.as` và `com.google.android.as.oss` để giải phóng ~200–250 MB RAM.
- **Motorola (MyUX / Hello UI):**
  - **CẤM ĐỤNG:** `com.google.android.overlay.modules.healthfitness.forframework` (gây crash Settings), `com.motorola.android.systemui.overlay.*` (kẹt boot), `com.motorola.launcher3` (hỏng vuốt đa nhiệm Recent Apps), `com.motorola.slpc_sys` (cảm biến Moto Display).
  - **BẪY CRASH VIDEO:** KHÔNG `disable-user` hai gói `com.motorola.mobiledesktop` & `.core` (gây văng màn hình khóa khi xem video). Thay vào đó: gỡ khỏi Doze Whitelist + khóa `appops` (`RUN_IN_BACKGROUND` & `RUN_ANY_IN_BACKGROUND ignore`).
  - Giữ `com.motorola.batterycare` (bảo vệ sạc 80%) và `com.motorola.ccc.ota` + `ccc.devicemanagement` (nếu cần cập nhật OTA).
  - **Bloatware ưu tiên diệt sạch trên Moto:** Bộ 3 Meta (`com.facebook.services`, `appmanager`, `system`), nhóm tự tải app (`com.dti.motorola`, `com.aura.oobe.*`, `ironsource`, `com.inmobi.*`, `glance`, `taboola`), rác nhà mạng Mỹ (`dish.*`, `sprint.*`, `attvowifi`, `verizon.loginengine`, `vzw.pco`).

### C. Quy tắc phân tầng xử lý App Bên thứ 3 (3P Apps)
1. **Nhóm Khóa cứng chạy ngầm (`RUN_IN_BACKGROUND ignore` + `RUN_ANY_IN_BACKGROUND ignore` + `standby-bucket restricted` + `am force-stop`):**
   - Áp dụng cho app TMĐT, tiện ích nhà mạng, IoT lỗi CPU, mạng xã hội phụ: `Shopee`, `Lazada` (`:widgetProvider`), `My Viettel` (`com.viettel.appviettel` - hay ngụy trang tên tiến trình và ngốn ~300MB RAM), `OneDrive`, `Alexa` (`com.amazon.dee.app`), `Facebook Lite`, app IoT kẹt vòng lặp.
   - *Lưu ý:* Kiểm tra và gỡ khỏi Doze Whitelist (`dumpsys deviceidle whitelist -<pkg>`) trước khi khóa.
2. **Nhóm Siết nhẹ Cân bằng (CHỈ chạy `cmd appops set <pkg> RUN_IN_BACKGROUND ignore`):**
   - Áp dụng cho app liên lạc chính cần đổ chuông VoIP tức thì: `Zalo` (`com.zing.zalo`), `Messenger` (`com.facebook.orca`), `Telegram` (`org.telegram.messenger`).
   - **CẤM** bật `RUN_ANY_IN_BACKGROUND ignore` (trừ khi người dùng đã bật sẵn và test chuông ổn) và **CẤM** đưa vào `restricted` để bảo toàn kênh FCM push.
3. **Nhóm Giữ nguyên 100%:** App báo động Camera an ninh gia đình (`DMSS`, `KBVISION`, `Imou`, `Ezviz`...) nếu người dùng cần cảnh báo chuyển động thời gian thực.

---

## 3. QUY TRÌNH THỰC THI 3 GIAI ĐOẠN TỰ ĐỘNG

### GIAI ĐOẠN 1: Quét Tĩnh & Đo Lường Động (100% Read-only)
1. **Nhận diện & Lưu Baseline:**
   - Kiểm tra `adb devices -l`, model, SoC, Android/SDK, Carrier (`ro.carrier`), trạng thái Root, SIM (`dumpsys isub`), Device Policy/PAKS.
   - Xuất baseline: `pm list packages -e --user 0`, `-d`, `-3`, `-s`.
2. **Đo lường động tìm thủ phạm:**
   - **RAM & ZRAM:** `/proc/meminfo` (`MemAvailable`, `SwapTotal`, `SwapFree`), `dumpsys meminfo` (Top 20 RSS/PSS), `dumpsys activity lmk` (`LMKD kills`), kiểm tra RAM ảo (RAM Boost / RAM Plus).
   - **Pin, Doze & Mạng:** `dumpsys batterystats`, `dumpsys deviceidle` (kiểm tra Doze Whitelist bị bloatware chiếm), `dumpsys alarm` (tìm alarm 5G, MQTT, AdsTracking), kiểm tra `mobile_data_always_on`, `wifi_scan_always_enabled`, `preferred_network_mode`.
   - **CPU & Nhiệt độ:** `top -n 1 -b` (kiểm tra `% idle`, `[kswapd0]` và app kẹt CPU), `dumpsys thermalservice`.
3. **Đối chiếu UAD-ng + Prune & Xuất 3 Bảng Kế Hoạch:**
   - **Bảng 1:** Danh sách `pm disable-user --user 0` (kèm gỡ 3P rác nếu có).
   - **Bảng 2:** Danh sách khóa nền `appops` (chia rõ *Khóa cứng* vs *Siết nhẹ cân bằng*).
   - **Bảng 3:** Tinh chỉnh hệ thống (`wifi_scan_always_enabled 0`, `mobile_data_always_on 0`, tắt `adaptive_connectivity` nếu lỗi dò 5G, tư vấn tắt RAM ảo và hạ 5G → LTE trên UI, biên dịch ART).
   - **DỪNG LẠI CHỜ NGƯỜI DÙNG DUYỆT.**

### GIAI ĐOẠN 2: Thực Thi Phân Tầng & Kiểm Chứng Sau Reboot
1. **Bước 2A:** Tạo `rollback_<ten_may>.bat` → Gỡ bloatware khỏi Doze Whitelist → Chạy Bảng 2 + tinh chỉnh Settings ở Bảng 3 → Kiểm tra `top` xác nhận tiến trình ngốn CPU đã tắt.
2. **Bước 2B:** Thực thi từng gói ở Bảng 1, kiểm tra mã trả về (`Success` / `non-disable`).
3. **Bước 2C:** Chạy `dumpsys batterystats --reset` → Chạy `cmd package compile -m speed-profile -a` → Hướng dẫn người dùng chỉnh UI (LTE / tắt RAM ảo nếu có) và **Reboot máy**.
4. **Hậu kiểm sau Reboot (~3–5 phút):** Đo lại `MemAvailable`, `SwapFree`, `LMKD`, `CPU idle`, `kswapd0`, `thermalservice`, xác nhận IMS/VoLTE hoạt động chuẩn → Xuất bảng **So sánh Trước & Sau** và lưu Engram.

### GIAI ĐOẠN 3: Nghiệm Thu Qua Đêm (~7–9 tiếng nghỉ thực tế — Read-only)
Sáng hôm sau (không reset pin), cắm cáp đo ngay:
- Tốc độ tụt pin tắt màn hình (`%/giờ` và `mAh/giờ`), tỷ lệ `% Deep Doze`.
- Xác nhận các gói đã tắt/khóa cứng đạt `0 mAh / 0 wakeup`, nhóm chat siết nhẹ giảm >95% wakeup nhưng vẫn nhận đủ FCM push/cuộc gọi.
- Đo độ bền `MemAvailable`, `SwapFree`, `kswapd0 = 0%` và nhiệt độ nghỉ → Chốt hồ sơ nghiệm thu vào Engram.

---

## 4. BẢNG THAM CHIẾU CHUẨN NGHIỆM THU (BENCHMARK THỰC TẾ)

| Thiết bị tham chiếu | Hao pin chờ sau tối ưu | Deep Doze (Screen-off) | MemAvailable duy trì | Nhiệt độ nghỉ (Pin / CPU) |
|---|---|---|---|---|
| **Pixel 7a** (Tensor G2, 8GB, eSIM LTE) | **~0.83% / giờ** (~33 mAh/h) | **98.5%** | **1.60 – 1.90 GB** (`LMKD=0`) | **29.4°C** / 38–40°C |
| **Moto G Stylus 2024** (SD 6 Gen 1, 8GB, Wi-Fi) | **~0.26% / giờ** (~13 mAh/h) | **90.6%** | **4.15 – 4.41 GiB** (`kswapd0=0%`) | **29.0°C** / 37°C |
