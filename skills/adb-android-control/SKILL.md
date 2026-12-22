---
name: adb-android-control
description: >-
  Use when auditing an Android device over ADB (read-only RAM, battery,
  wakeup, Doze baseline) or safely debloating and restricting background
  battery and RAM hogs on Android 5+ with a rollback file. For on-screen
  control (tap, swipe, type, read screen) use the built-in phone tools instead.
---

# ADB Android Control & Safe Debloater

> **OpenMausBot (WSL2) — đọc trước khi dùng:**
> - **Điều khiển màn hình** (đọc, chạm, vuốt, gõ, chụp, mở app) dùng **bộ công cụ `phone` có sẵn** (skill `phone-harness`), KHÔNG dùng `adb_ui.ps1`. Skill này trong OpenMausBot chỉ dùng cho: **kiểm tra đọc-only (audit)**, **dọn rác / hạn chế chạy nền** theo `references/debloat-sop.md`, và tra cứu mẹo trong `references/ui-automation-patterns.md`.
> - Không điều khiển máy cùng lúc với Antigravity hay bot khác.
> - **Chạy script PowerShell từ WSL2** (luôn chạy bản trên ổ C:, luôn ép adb WinGet 37.0.3 đứng trước — nếu không PowerShell sẽ gọi adb Sdk 37.0.1 và làm sập adb server dùng chung):
>   ```bash
>   cd /mnt/c && /mnt/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe -NoProfile -ExecutionPolicy Bypass -Command '$env:Path = "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\Google.PlatformTools_Microsoft.Winget.Source_8wekyb3d8bbwe\platform-tools;" + $env:Path; & "$env:USERPROFILE\.gemini\config\skills\adb-android-control\scripts\adb_debloat_audit.ps1" -Serial "<SERIAL>" -OutDir "$env:USERPROFILE\android-audit\<Device>"' < /dev/null
>   ```
> - **Lệnh adb trực tiếp** (Phase 2: `pm`, `cmd appops`, `am`, `settings`, `dumpsys`) gọi bằng `"$OMB_ADB_PATH" -s <SERIAL> shell ...` (không dùng `adb` Linux). File rollback viết ra `%USERPROFILE%\android-audit\<Device>\rollback_<device>.bat`.
> - Phase 2 (tắt/gỡ gói, appops, settings, reboot) là thay đổi trên máy thật: chỉ chạy sau khi User duyệt bảng kế hoạch, và phải tạo file rollback trước.

Unified toolkit for natural UI automation (`Observe → Act → Verify`) and reversible, evidence-based Android debloating over ADB on Windows.

> For legacy **Android 4.0–4.4 (API 14–19)** devices where `pm disable-user` throws `SecurityException`, pair this skill with [android4-optimization](../android4-optimization/SKILL.md).

## Core Assets

- **UI Control Helper:** [adb_ui.ps1](./scripts/adb_ui.ps1) — Inspect screen state, dump XML nodes with center coordinates, tap by text/desc/id, wait for elements, scroll proportionally, type escaped ASCII, send keyevents, launch apps, and save binary-safe screenshots.
- **Read-Only Audit Collector:** [adb_debloat_audit.ps1](./scripts/adb_debloat_audit.ps1) — Export baseline packages, RAM/ZRAM, `batterystats`, `alarm`, `deviceidle`, `top`, and `settings` before making any changes.
- **UI Automation Patterns:** [ui-automation-patterns.md](./references/ui-automation-patterns.md) — Handling asleep/locked screens, Flutter/WebView/Canvas fallbacks, Unicode typing, Settings deep-links, and wireless ADB.
- **Safe Debloater SOP:** [debloat-sop.md](./references/debloat-sop.md) — Safety blocklist (IMS/VoLTE/eSIM/OEM traps), 3-phase execution, tiered `appops`, and mandatory rollback generation.

---

## 1. Device Targeting & Safety Rules

1. **Always check & lock `-Serial`:** Run `adb devices -l` first. Never issue un-targeted `adb` commands when more than one device/emulator is attached.
2. **Verify screen state before UI actions:** Check wakefulness and lockscreen state with `-Action state`. If asleep, wake with `-Action key -Key wakeup`. If PIN/biometric locked, ask the user to unlock on the device.
3. **Never blind-tap or blind-debloat:** Resolve UI coordinates from a live dump/screenshot; back every package disable/restriction with measured baseline metrics and a `rollback_<device>.bat`.

---

## 2. Natural UI Control (`Observe → Act → Verify`)

Run commands via [adb_ui.ps1](./scripts/adb_ui.ps1):

| Goal | Example Command |
|---|---|
| Check wake, lock, size, foreground app | `powershell -NoProfile -File "<skill>\scripts\adb_ui.ps1" -Action state` |
| List visible/clickable UI elements | `... -Action dump` (add `-All` for empty containers, `-Out ui.xml` to save raw XML) |
| Tap by text / desc / resource-id | `... -Action tap -Text "Disable" -Contains` (or `-Desc`, `-Id`, `-Index 0`) |
| Wait for UI element then tap | `... -Action wait -Text "OK" -TimeoutSec 8 -TapOnMatch` |
| Natural proportional scroll | `... -Action scroll -Direction down -DurationMs 350` (`up`/`down`/`left`/`right`) |
| Type ASCII text safely | `... -Action type -Text "hello world" -Enter` |
| Send navigation / hardware key | `... -Action key -Key back` (`home`, `enter`, `wakeup`, `recents`, `volup`, `voldown`) |
| Open app or App Info page | `... -Action launch -Package com.example.app` / `-Action appinfo -Package ...` |
| Binary-safe screenshot | `... -Action screenshot -Out ".\screen.png"` |

### Handling Non-Standard Screens
- **WebView / Flutter / Canvas:** If `dump` shows few or unlabeled nodes, take a `screenshot`, view it with `read_file`, and tap calculated coordinates (`-Action tap -X <x> -Y <y>`).
- **`FLAG_SECURE` screens (banking, DRM, password managers):** Both `uiautomator` and `screencap` are blocked by Android; ask the user to perform that step manually.
- **Vietnamese / Unicode input:** Android `input text` only handles ASCII. Use unaccented search keywords, share intents, or ADBKeyBoard (see [ui-automation-patterns.md](./references/ui-automation-patterns.md)).

---

## 3. Safe Debloater & Background Optimization

Follow the 3-phase workflow in [debloat-sop.md](./references/debloat-sop.md):

1. **Phase 1 — Read-Only Audit:** Run [adb_debloat_audit.ps1](./scripts/adb_debloat_audit.ps1) into an isolated device directory (`<workspace>\<DeviceName>\`), identify RAM/wakeup/Doze culprits, filter against the safety blocklist, and present a 3-table plan (**Disable/Uninstall**, **Tiered `appops`**, **System Tweaks**) for user approval.
2. **Phase 2 — Reversible Execution:** Generate `rollback_<device>.bat` first, then apply changes:
   - System bloat: `pm disable-user --user 0 <pkg>` (reversible via `pm enable`).
   - Chat/VoIP apps needing instant push (Zalo, Messenger, Telegram): **only** `RUN_IN_BACKGROUND ignore` (never `RUN_ANY_IN_BACKGROUND ignore` or `restricted`).
   - Heavy background hogs (e.g., Facebook, Shopee): `RUN_IN_BACKGROUND ignore` + `RUN_ANY_IN_BACKGROUND ignore` + `set-standby-bucket restricted` + `am force-stop`.
3. **Phase 3 — Verification:** Re-measure post-reboot and after overnight idle (`MemAvailable`, `% Deep Doze`, drain `%/hr`, VoLTE/SIM health).

---

## Common Pitfalls

- **PowerShell `>` corrupts PNGs:** Never use `adb exec-out screencap -p > screen.png` in Windows PowerShell; always use `adb_ui.ps1 -Action screenshot` (`adb pull`).
- **Missing spaces/quotes in `input text`:** Raw spaces truncate text; use `adb_ui.ps1 -Action type`.
- **Disabling carrier/OEM dependencies:** Never touch IMS/VoLTE (`org.codeaurora.ims`, `com.shannon.imsservice`), `*euicc*`, `*nfc*`, `*carrierconfig*`, or OEM traps (`com.evenwell.bokeheditor`, `com.motorola.mobiledesktop`, `com.google.android.turboadapter`).
