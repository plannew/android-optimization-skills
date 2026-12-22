# Bộ kỹ năng tối ưu Android qua ADB

Ba kỹ năng cho trợ lý AI và một quy trình chuẩn (SOP) giúp xác định ứng dụng tiêu hao pin, RAM hoặc CPU trên máy Android không root. **Bắt đầu bằng đo đạc chỉ đọc.** Trước khi thay đổi, hãy duyệt từng gói và chuẩn bị cách khôi phục theo đúng thiết bị.

| Tài liệu | Khi nào nên dùng |
| --- | --- |
| [SOP tiếng Việt](docs/SOP_TOI_UU_ANDROID_CHUAN.md) | Lập hồ sơ máy, duyệt kế hoạch, so sánh trước và sau khi khởi động lại, theo dõi pin qua đêm. |
| [adb-android-control](skills/adb-android-control/SKILL.md) | Android 5 trở lên. Đo RAM, pin, Doze, kiểm tra các gói cần giữ và phân nhóm ứng dụng chạy nền. |
| [xiaomi-hyperos-optimization](skills/xiaomi-hyperos-optimization/SKILL.md) | Xiaomi, Redmi và POCO. Đối chiếu loại gói, phiên bản ROM và danh sách thành phần cần giữ trước khi áp dụng SOP. |
| [android4-optimization](skills/android4-optimization/SKILL.md) | Android 4.x (API 14–19). Xem quy trình riêng cho máy cũ, giới hạn của ADB, chứng chỉ và phát video. |

## Cấu trúc

```text
docs/
└── SOP_TOI_UU_ANDROID_CHUAN.md
skills/
├── adb-android-control/
│   ├── SKILL.md
│   ├── references/
│   │   ├── debloat-sop.md
│   │   └── ui-automation-patterns.md
│   └── scripts/
│       ├── adb_debloat_audit.ps1
│       └── adb_ui.ps1
├── android4-optimization/
│   ├── SKILL.md
│   ├── references/QUY_TRINH_TOI_UU_ANDROID_4X.md
│   └── scripts/disable_bloatware.ps1
└── xiaomi-hyperos-optimization/
    └── SKILL.md
```

## Cài cho trợ lý AI

Chép nguyên ba thư mục con của `skills/` vào **một** đích phù hợp bên dưới. Mỗi thư mục phải có dạng `<đích>/<tên-kỹ-năng>/SKILL.md`. Nếu đã có bản cùng tên, sao lưu và so sánh trước khi thay. Giữ thư mục `docs/` trong bản clone để dẫn trợ lý đến SOP.

| Trợ lý | Thư mục đích |
| --- | --- |
| [Claude Code](https://code.claude.com/docs/en/skills) | `~/.claude/skills/` |
| [Codex](https://developers.openai.com/codex/skills/) | `~/.agents/skills/` |
| [Gemini CLI](https://geminicli.com/docs/cli/skills/) | `~/.gemini/skills/` |
| [Antigravity](https://antigravity.google/docs/skills/?tab=ide) | `~/.gemini/config/skills/` |
| OpenMausBot tự lưu trữ | `<OMB_DATA_DIR>/workspaces/<BOT_ID>/skills/` của bot cần dùng. Kiểm tra danh sách kỹ năng của bot sau khi chép. |

`~` là thư mục người dùng của môi trường chạy trợ lý. Mở cuộc trò chuyện mới, kiểm tra trợ lý tìm được ba tên trên và yêu cầu đọc SOP. Ví dụ khi mở tại thư mục gốc của kho mã

> Đọc docs/SOP_TOI_UU_ANDROID_CHUAN.md và chọn kỹ năng phù hợp với máy. Chỉ thực hiện giai đoạn 1. Báo cáo ứng dụng tiêu hao tài nguyên, những gói cần giữ và kế hoạch khôi phục. Chờ tôi duyệt trước khi thay đổi.

## Thu thập số liệu trên Windows

Dùng PowerShell có Android Platform Tools trong `PATH`. Sau khi cho phép gỡ lỗi USB trên máy, mở PowerShell ở thư mục gốc của kho mã và chạy

```powershell
adb devices -l
$serial = Read-Host 'Nhập serial của đúng máy có trạng thái device'
$out = Join-Path $HOME ("android-audit/" + (Get-Date -Format 'yyyyMMdd-HHmmss'))
& .\skills\adb-android-control\scripts\adb_debloat_audit.ps1 -Serial $serial -OutDir $out
```

- Đặt dữ liệu đo và tệp khôi phục ngoài kho mã. Kết quả có thể chứa định danh SIM, tài khoản và cấu hình riêng. Thay các ký hiệu như `<ANDROID_WORKSPACE>`, `<Device>` và `<SERIAL>` trong tài liệu bằng giá trị cục bộ trước khi dùng.
- `adb_ui.ps1` có thể chạm và nhập liệu. Trong OpenMausBot, dùng tính năng điều khiển điện thoại tích hợp cho thao tác màn hình.
- **`disable_bloatware.ps1` thay đổi thiết bị.** Danh sách mẫu dành cho Sony/DoCoMo. Rà lại từng gói trước khi dùng, đặc biệt là bàn phím và trình khởi chạy. Tham số bắt buộc `-DeviceSerial` nhận đích ADB TCP dạng `<IP>:<PORT>`. Có thể chỉ định `-AdbPath` nếu ADB nằm ngoài Android SDK mặc định.
- Ghi lại trạng thái từng gói và sao lưu dữ liệu ứng dụng trước khi gỡ. Lệnh bật lại gói không phục hồi được dữ liệu đã xóa. Kiểm tra gọi điện, thông báo và ứng dụng thiết yếu sau từng nhóm thay đổi.

## Nguồn tham khảo

- [UAD-ng](https://github.com/Universal-Debloater-Alliance/universal-android-debloater-next-generation) và [cyb3rl00m/prune-debloater](https://github.com/cyb3rl00m/prune-debloater) dùng để đối chiếu gói ứng dụng. Ưu tiên danh sách cần giữ theo máy và ROM.
- [SkyTubeLegacy](https://github.com/SkyTubeTeam/SkyTubeLegacy) là mã nguồn tham khảo cho [quy trình Android 4.x](skills/android4-optimization/references/QUY_TRINH_TOI_UU_ANDROID_4X.md). Kho này không kèm APK, chứng chỉ, khóa ký hay dữ liệu đo thô.
