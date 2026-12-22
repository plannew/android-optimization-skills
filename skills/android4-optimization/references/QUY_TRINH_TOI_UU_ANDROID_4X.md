# Quy trình Tối ưu hóa Máy Android 4.x (API 14–19) Không Cần Root

Tài liệu này tổng hợp quy trình chuẩn hóa và các giải pháp kỹ thuật đã kiểm chứng thực tế (trên **Sony Xperia Tablet Z SO-03E — Android 4.1.2, API 16, không Root**) để có thể áp dụng tái sử dụng cho các điện thoại và máy tính bảng chạy **Android 4.0.x – 4.4.x** trong tương lai.

---

## 1. Kết nối ADB (USB & Wi-Fi TCP/IP 5555)

1. **Đường dẫn công cụ trên PC:**
   - ADB & Fastboot: `%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe`
   - Android Build-Tools (`aapt`, `zipalign`, `apksigner`, `dexdump`): `%LOCALAPPDATA%\Android\Sdk\build-tools\34.0.0\`
   - JDK 21 (`keytool`, build Gradle): `%JAVA_HOME%`
2. **Lưu ý thiết bị Sony cũ khi cắm USB:**
   - Nhiều máy Sony/Xperia đời Android 4.x mặc định gắn USB ở chế độ CD-ROM ảo PC Companion (`PID_418D`) nên ADB không nhận ngay. Cần vào **Cài đặt → Kết nối Xperia / Kết nối USB → Bỏ chọn "Cài đặt phần mềm" (Install software)** và bật **Gỡ lỗi USB (USB Debugging)** để chuyển sang `PID_518D`.
3. **Bật ADB qua Wi-Fi (không cần dây):**
   ```powershell
   adb devices -l
   adb tcpip 5555
   adb connect <IP_THIET_BI>:5555
   ```
   > **Lưu ý:** Khi màn hình Android 4.x tắt quá lâu, chính sách tiết kiệm pin có thể ngắt Wi-Fi (`error 10060` / `closed`). Khi chạy tác vụ dài, giữ sáng màn hình hoặc cắm kèm USB.

---

## 2. Đặc thù Shell (`mksh`) & Giới hạn Quyền trên Android 4.x

Hệ điều hành Android 4.1–4.4 có shell `mksh` rất tối giản, cần tuân thủ các nguyên tắc sau khi viết lệnh/script PowerShell qua ADB:
- **Không có các lệnh hiện đại:** Không dùng `grep`, `head`, `tail`, `wm`, `settings` trong `adb shell` (Android 4.1.2 thiếu hoàn toàn hoặc chưa hỗ trợ). Thay vào đó, xuất dữ liệu thô ra rồi lọc phía Windows PowerShell bằng `Select-String` / `Where-Object`.
- **Lỗi `rm -f`:** Binary `toolbox rm` trên Android 4.x báo lỗi `rm failed for -f` nếu truyền cờ `-f`. Chỉ dùng `rm /duong/dan/file`.
- **Chặn `pm disable-user` từ `uid=2000(shell)`:** Máy không root chạy `adb shell pm disable-user <pkg>` sẽ bị `SecurityException: Permission Denial: attempt to change component state`. Phải dùng cách tự động hóa UI qua `uiautomator` + `input tap` (xem Mục 3).
- **Chụp giao diện không cần quyền cao:** Dùng `uiautomator dump /data/local/tmp/ui.xml` và `cat /data/local/tmp/ui.xml` (hoặc `adb pull`).

---

## 3. Gỡ & Đóng băng (Disable) Bloatware Không Cần Root

### Bước 3.1: Gỡ ứng dụng người dùng & gói cập nhật hệ thống (`/data/app/`)
Các ứng dụng hệ thống từng được cập nhật từ Play Store/nhà mạng sẽ chiếm dung lượng trong `/data/app/`. Có thể gỡ phần cập nhật hoặc gỡ hẳn app thứ 3 qua:
```powershell
adb shell pm uninstall <package_name>
```
- Xem danh sách gói thứ 3: `adb shell pm list packages -3`
- Xem danh sách toàn bộ gói: `adb shell pm list packages`
- Xem gói đang tắt: `adb shell pm list packages -d`

### Bước 3.2: Tự động hóa bấm "Tắt / Vô hiệu hoá" (Disable) qua UIAutomator
Với ứng dụng hệ thống gốc nằm ở `/system/app/` không thể `pm uninstall`, sử dụng vòng lặp mở thẳng trang chi tiết từng gói trong Cài đặt rồi dùng tọa độ từ `uiautomator` để bấm:
1. Mở trang thông tin ứng dụng:
   ```powershell
   adb shell "am start -W -a android.settings.APPLICATION_DETAILS_SETTINGS -d package:<package_name>"
   ```
2. Dump UI (`uiautomator dump /data/local/tmp/ui.xml`), tìm nút có nhãn `"Vô hiệu hoá"` / `"Tắt"` / `"Disable"` (hoặc `"Gỡ cài đặt cập nhật"` nếu vẫn còn bản update) để lấy tâm tọa độ `[x, y]` rồi `adb shell input tap <x> <y>`.
3. Dump lại (hoặc dùng tọa độ đã calibrate) để bấm nút `"OK"` xác nhận.
- Tham khảo kịch bản mẫu chạy thực tế trên 44+ gói DoCoMo/Sony/Google cũ tại: [disable_bloatware.ps1](../scripts/disable_bloatware.ps1).
- Sau khi hoàn tất, **khởi động lại máy (`adb reboot`)** để dọn sạch tiến trình nền và kiểm tra lại RAM bằng `adb shell cat /proc/meminfo`.

---

## 4. Cập nhật Chứng chỉ Bảo mật Gốc (Root CA) & TLS 1.2

Android 4.x phát hành năm 2012–2014 thiếu hầu hết các chứng chỉ gốc mới (Let's Encrypt ISRG, Google Trust Services R1–R4, DigiCert G2/G3, Sectigo R46...), dẫn tới lỗi HTTPS/SSL ở mọi ứng dụng và trình duyệt.

1. **Bộ 14 chứng chỉ `.cer` cần chuẩn bị riêng tại `<ANDROID_WORKSPACE>\certs`:**
   - Let's Encrypt: `ISRG_Root_X1.cer`, `ISRG_Root_X2.cer`
   - Google Trust Services: `GTS_Root_R1.cer`, `GTS_Root_R2.cer`, `GTS_Root_R3.cer`, `GTS_Root_R4.cer`
   - DigiCert: `DigiCert_Global_Root_G2.cer`, `DigiCert_Global_Root_G3.cer`
   - GlobalSign: `GlobalSign_Root_R3.cer`, `GlobalSign_Root_R6.cer`
   - Sectigo / USERTrust / Comodo: `USERTrust_RSA.cer`, `USERTrust_ECC.cer`, `COMODO_RSA.cer`, `Sectigo_Public_Server_Auth_R46.cer`
2. **Đẩy vào thiết bị và cài đặt:**
   ```powershell
   adb push "<ANDROID_WORKSPACE>\certs" /sdcard/Download/certs/
   ```
   Sau đó cài trong **Cài đặt → Bảo mật → Cài đặt từ bộ nhớ** (yêu cầu máy đã đặt PIN/Mật khẩu khóa màn hình do cơ chế Credential Storage của Android 4.x).
3. **Lưu ý TLS 1.2 trên Android 4.1 – 4.4 (`API 16–19`):**
   - Hệ thống Android 4.1.2 có hỗ trợ TLS 1.2 ở tầng OpenSSL/Conscrypt nhưng tắt mặc định trên `SSLSocket`. Các app biên dịch riêng cho Android 4.x nên gọi `TLSSocketFactory.setAsDefault()` (ghi đè `HttpsURLConnection.setDefaultSSLSocketFactory`) ngay tại `Application.onCreate()`.

---

## 5. Khắc phục Lỗi Mất Icon Launcher trên Android 4.x (`mipmap-anydpi-v26`)

- **Hiện tượng:** Cài APK thành công (`Success`), app chạy được qua `am start`, nhưng **không hiện icon** trên màn hình chính / App Drawer của Launcher Android 4.x (như Sony Xperia Home), hoặc Launcher báo `NullPointerException` ở `PackageItemInfo.loadIcon()`.
- **Nguyên nhân:** `AssetManager` của Android 4.x không hiểu mã mật độ `DENSITY_ANY (0xfffe = 65534)` dùng cho `res/mipmap-anydpi-v26/ic_launcher.xml` (`<adaptive-icon>`, vốn chỉ hỗ trợ từ API 26). Nó tưởng `65534` là độ phân giải siêu cao và chọn file XML đó làm icon; hệ thống 4.x giải mã XML adaptive-icon trả về `null`.
- **2 cách xử lý:**
  1. **Khi biên dịch từ mã nguồn:** Xóa thư mục `app/src/main/res/mipmap-anydpi-v26` trước khi chạy Gradle để APK chỉ chứa các file ảnh PNG (`mipmap-mdpi` đến `mipmap-xxxhdpi`).
  2. **Khi vá trực tiếp APK có sẵn:** Sửa bảng chuỗi `resources.arsc` bằng cách thay đường dẫn `res/XX.xml` (trỏ tới adaptive icon) thành đường dẫn `res/YY.png` (trỏ tới PNG mipmap có **cùng độ dài ký tự**), sau đó chạy:
     ```powershell
     zipalign.exe -f -v 4 in.apk aligned.apk
     apksigner.bat sign --ks <keystore.jks> --v1-signing-enabled true --v2-signing-enabled true --min-sdk-version 14 --out final.apk aligned.apk
     ```
  3. **Kiểm tra chắc chắn:** Chạy `aapt.exe dump badging final.apk | Select-String "application-icon"` — toàn bộ phải trỏ tới `.png`, kể cả `application-icon-65534`.

---

## 6. Giải pháp Xem YouTube trên Android 4.x (`SkyTube Legacy Custom`)

- **APK ngoài kho tương thích Android 4.0+ (API 14+):** `<ANDROID_WORKSPACE>\SkyTubeLegacy-v3.000-android4.apk` (`versionName 3.000`, `versionCode 60`).
- **Trường hợp YouTube thay đổi thuật toán sau này cần build lại từ mã nguồn `SkyTubeTeam/SkyTubeLegacy`:**
  1. Cập nhật phiên bản `com.github.SkyTubeTeam:NewPipeExtractor:<latest-tag>` trong `app/build.gradle` và giữ dependency `com.github.google.ExoPlayer:exoplayer-hls:r2.9.6`.
  2. Xóa `app/src/main/res/mipmap-anydpi-v26` để không mất icon.
  3. Gọi `TLSSocketFactory.setAsDefault()` cho `Build.VERSION.SDK_INT <= Build.VERSION_CODES.KITKAT` ngay trong `SkyTubeApp.onCreate()`.
  4. Trong `StreamSelectionPolicy.java` + `DatasourceBuilder.java` + `YouTubePlayerV2Fragment.java`:
     - Bật fallback `withAllowVideoOnly(true).withHlsFallback(true)` khi không lấy được luồng gộp (muxed).
     - Với thiết bị Android `< 21` (`API 14–20`), đổi ưu tiên format video thành `[MPEG_4, v3GPP, WEBM]`, ưu tiên codec `avc` (H.264), lọc bỏ codec phần cứng Android 4.x không giải mã được (`av01`, `vp9`, `vp09`, `hev*`, `hvc*`), và lọc bỏ audio `opus`/`WEBMA_OPUS` để ưu tiên `M4A` (AAC).
  5. **MultiDex & Desugaring trên Dalvik (Android 4.x):** Các thư viện Java 8+ desugared (`j$.*`) nằm trong `classes2.dex`. Tránh gọi trực tiếp `j$.time.*` ngay trong class `Application` trước khi `MultiDex.install()` chạy xong (lỗi `preloadPrettyTime` chỉ là tác vụ khởi động nền có bắt lỗi, không làm sập app).
