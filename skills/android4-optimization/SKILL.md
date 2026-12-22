---
name: android4-optimization
description: "Optimize non-rooted legacy Android 4.x (API 14–19) via ADB: UIAutomator debloat, modern Root CA install, adaptive icon fix, and SkyTube Legacy with H.264/TLS 1.2."
---

# Android 4.x (API 14–19) Non-Root Optimization Playbook

Use this skill whenever the user asks to optimize, debloat, update Root CA certificates, fix missing app launcher icons, or enable modern YouTube playback on a legacy **Android 4.0 – 4.4** device (non-rooted).

## Core Reference & Local Assets

- Full Vietnamese runbook: [QUY_TRINH_TOI_UU_ANDROID_4X.md](references/QUY_TRINH_TOI_UU_ANDROID_4X.md)
- Automated UIAutomator bloatware disabler script: [disable_bloatware.ps1](scripts/disable_bloatware.ps1)
- 14 Root CA `.cer` files (external, not bundled): `<ANDROID_WORKSPACE>\certs`
- External YouTube client, not bundled (`API 14+`): `<ANDROID_WORKSPACE>\SkyTubeLegacy-v3.000-android4.apk`

## Toolchain Paths (Windows Host)

- `adb.exe`: `%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe`
- Build-tools (`aapt.exe`, `zipalign.exe`, `apksigner.bat`, `dexdump.exe`): `%LOCALAPPDATA%\Android\Sdk\build-tools\34.0.0`
- JDK 21: `%JAVA_HOME%`

## Step-by-Step Workflow

### 1. Connect & Inspect Device (ADB Shell Quirks)
- **Sony USB quirk:** If USB shows virtual CD-ROM mode (`PID_418D`), ask user to turn off PC Companion / "Install software" in Xperia USB settings and re-enable USB Debugging (`PID_518D`), then run `adb tcpip 5555` and `adb connect <ip>:5555`.
- **Android 4.x `mksh` limits:**
  - `grep`, `head`, `tail`, `wm`, and `settings` may be missing — always pipe `adb shell` output to PowerShell `Select-String`.
  - `rm -f <file>` fails (`rm failed for -f`) — use `rm <file>` without `-f`.
  - Wi-Fi may disconnect when the screen sleeps (`error 10060` / `closed`). Ask user to wake/unlock the screen if `dumpsys window windows` shows `Keyguard`.

### 2. Uninstall & Disable Bloatware Without Root
1. Uninstall user apps & `UPDATED_SYSTEM_APP` updates from `/data/app/`:
   `adb shell pm uninstall <package>`
2. System apps in `/system/app/` throw `SecurityException` on `adb shell pm disable-user` (`uid=2000`). Automate disabling via Settings UI:
   - Launch `adb shell "am start -W -a android.settings.APPLICATION_DETAILS_SETTINGS -d package:<pkg>"`
   - Run `uiautomator dump /data/local/tmp/ui.xml`, parse the center coordinates of the `"Disable"` / `"Vô hiệu hoá"` / `"Tắt"` button and confirmation `"OK"`, and send `input tap <x> <y>`.
   - Review and adapt the package list in `disable_bloatware.ps1` before use. Pass `-DeviceSerial "<IP>:<PORT>"` for the approved ADB TCP endpoint and optionally `-AdbPath` for the Windows ADB executable. This script changes device settings.
3. Reboot (`adb reboot`) and verify freed storage (`df`) and RAM (`cat /proc/meminfo`).

### 3. Install Modern Root CA Certificates & Enable TLS 1.2
- Push the 14 `.cer` files from `<ANDROID_WORKSPACE>\certs\` (`ISRG Root X1/X2`, `GTS Root R1–R4`, `DigiCert G2/G3`, `GlobalSign R3/R6`, `USERTrust`, `COMODO`, `Sectigo`) to `/sdcard/Download/certs/`.
- Android 4.x requires a screen lock PIN/pattern before installing CA certificates via Settings → Security → Install from storage.
- For custom-built apps targeting Android 4.1–4.4 (`API <= 19`), call `TLSSocketFactory.setAsDefault()` in `Application.onCreate()` because TLS 1.2 exists in OpenSSL/Conscrypt but is disabled by default on `SSLSocket`.

### 4. Fix Missing Launcher Icons on Android 4.x (`mipmap-anydpi-v26`)
- **Cause:** Android 4.x `AssetManager` misinterprets `DENSITY_ANY` (`0xfffe` / `65534`) for `mipmap-anydpi-v26`, picking adaptive icon XML over PNGs and causing `PackageItemInfo.loadIcon()` `NullPointerException`.
- **Verification:** Check `aapt.exe dump badging <apk> | Select-String "application-icon"`. Every entry (including `65534`) must resolve to `.png`, not `.xml`.
- **Fixes:**
  - *Source builds:* Delete `app/src/main/res/mipmap-anydpi-v26` before running Gradle.
  - *Prebuilt APKs:* Patch the `res/XX.xml` path strings in `resources.arsc` to same-length `res/YY.png` mipmap paths, then `zipalign` and sign with `apksigner --v1-signing-enabled true --v2-signing-enabled true --min-sdk-version 14`.

### 5. Deploy or Rebuild YouTube Playback (`SkyTubeLegacy`)
- First try installing `SkyTubeLegacy-v3.000-android4.apk` via `adb install -r`.
- If YouTube changes break stream extraction later and a rebuild from `https://github.com/SkyTubeTeam/SkyTubeLegacy` is required:
  1. Update `NewPipeExtractor` in `app/build.gradle` and include `com.github.google.ExoPlayer:exoplayer-hls:r2.9.6`.
  2. Delete `app/src/main/res/mipmap-anydpi-v26`.
  3. Call `TLSSocketFactory.setAsDefault()` in `SkyTubeApp.onCreate()` for `API <= 19`.
  4. In `StreamSelectionPolicy.java` + `DatasourceBuilder.java` + `YouTubePlayerV2Fragment.java`:
     - Add `withAllowVideoOnly(true)` and `withHlsFallback(true)` fallback when no muxed stream is found.
     - For `Build.VERSION.SDK_INT > 0 && Build.VERSION.SDK_INT < 21`, rank `MPEG_4` (preferring `avc` / H.264) before `WEBM`, filter out codecs unsupported on Android < 4.4 (`av01`, `vp9`, `vp09`, `hev*`, `hvc*`), and filter out `opus` / `WEBMA_OPUS` audio in favor of `M4A` (AAC).
  5. Build `assembleOssRelease`, `zipalign`, and `apksigner` with `--min-sdk-version 14` (keeping v1+v2 signatures), then verify playback via `logcat` (`PLAYING:` and `state=3`).
