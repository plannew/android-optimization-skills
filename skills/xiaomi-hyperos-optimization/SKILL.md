---
name: xiaomi-hyperos-optimization
description: >-
  Use when auditing, debloating, or optimizing a non-rooted Xiaomi / Redmi /
  POCO phone or tablet running HyperOS or MIUI (China or Global ROM) over ADB:
  handles HyperOS split package rules (-3 disable-user vs -s uninstall --user 0),
  Xiaomi bootloop blocklist, China ROM telemetry/ad removal, Doze whitelist
  cleanup, OTA lock, and full offline rollback.
---

# Xiaomi HyperOS & MIUI Non-Root Optimization Playbook

> **Source Provenance:** Verified on Xiaomi Pad 5 Pro 12.4 (`22081281AC` / `dagu`, Snapdragon 870, HyperOS `OS2.0.10.0.ULZCNXM` / Android 14 China ROM) across two production rounds (`2026-11-27` & `2026-12-10`). Pair with `adb-android-control` for WSL2 ADB execution rules (`$OMB_ADB_PATH` WinGet 37.0.3).

## 1. Critical Xiaomi / HyperOS Safety Blocklist (NEVER Remove or Disable)

Removing any of the following on MIUI / HyperOS causes **bootloop to Mi Recovery**, broken Settings/Permissions, or lost device pairing:
- **Bootloop & Core Security Traps:**
  - `com.miui.securitycenter` (Security Center — **hard bootloop** if uninstalled)
  - `com.miui.securitycore`, `com.miui.securityadd`, `com.miui.guardprovider`
  - `com.lbe.security.miui` (Permission Manager — breaks runtime permissions & causes crashes)
  - `com.miui.powerkeeper` (Battery & Performance — disabling breaks refresh-rate switching & thermal profiles; leave enabled)
  - `com.xiaomi.finddevice` (Find Device — **hard bootloop** on lockscreen init)
  - `com.miui.core`, `com.miui.core.internal.services`, `com.miui.system`, `com.miui.rom`, `miui.systemui.plugin`
  - `com.xiaomi.account` (Mi Account — removing while signed in can lock device / break Settings)
  - `com.xiaomi.xmsf`, `com.xiaomi.xmsfkeeper` (Xiaomi Service Framework — push & system sync core)
  - `com.miui.home` (System Launcher — even with 3rd-party launcher, removing breaks Recents/gestures on HyperOS)
- **Ecosystem / Hardware Features (Keep if user uses Mi Share / Stylus / Keyboard):**
  - `com.xiaomi.mi_connect_service`, `com.miui.mishare.connectivity`, `com.milink.service` (Mi Share / Cross-device interconnect)
  - `com.miui.handwriting`, `com.miui.creation`, `com.xiaomi.touchservice` (Xiaomi Smart Pen / Keyboard support on Xiaomi Pads)
- **User Settings & Connectivity:**
  - Never alter `private_dns_mode` / `private_dns_specifier`.
  - Keep active keyboards (`com.google.android.inputmethod.latin`, `com.vng.inputmethod.labankey`) before disabling Chinese IMEs.

---

## 2. HyperOS Split Debloat Rule (`-3` vs `-s` Packages)

HyperOS blocks `pm disable-user --user 0` on `/system`, `/system_ext`, and `/product` packages (`SecurityException: Cannot disable system packages`), **but allows `pm disable-user --user 0` on preloaded `/data/app` (`-3`) apps**:

1. **Always check `pm list packages -3` and `pm path <pkg>` before removing anything.**
2. **Preloaded `/data/app` (`-3`) bloat** (e.g. `com.miui.cleanmaster`, `com.miui.huanji`, `com.miui.newmidrive`, `cn.wps.moffice_eng.xiaomi.lite`, `com.microsoft.office.officehubrow`, `com.xiaomi.shop`, `com.xiaomi.vipaccount`, `com.baidu.input_mi`, `com.iflytek.inputmethod.miui`):
   - **MUST use `pm disable-user --user 0 <pkg>`** (do **NOT** use `pm uninstall --user 0`, because pure `/data/app` preloads lack a `/system` stub and `cmd package install-existing` cannot restore them offline without an APK backup).
   - `pm disable-user --user 0` freezes them cleanly (`new state: disabled-user`) and restores offline in 1 second via `pm enable --user 0 <pkg>`.
3. **System-partition (`-s`) bloat** (backed by `/system`, `/system_ext`, `/product`, or updated system apps):
   - Try `pm disable-user --user 0 <pkg>` first; when HyperOS rejects it, run `pm uninstall --user 0 <pkg>`.
   - Because the base APK stays on the read-only system partitions, `cmd package install-existing --user 0 <pkg>` restores it 100% offline.

---

## 3. Verified Xiaomi / HyperOS China ROM Debloat Catalog

Always verify against Phase 1 baseline (`adb_debloat_audit.ps1`) and present a 3-table plan for user approval first:

### A. Ads, Telemetry & Background Analytics
- `com.miui.systemAdSolution` (MSA — MIUI System Ads)
- `com.miui.analytics` (Analytics)
- `com.miui.daemon` (MIUI Daemon background logger)
- `com.xiaomi.security.onetrack` (OneTrack telemetry)
- `com.xiaomi.ab` (`/product/app/system/system.apk` — disguised Xiaomi A/B ad/experiment service)
- `com.xiaomi.ugd` (User Growth telemetry)
- `com.xiaomi.joyose` (Cloud game/ad throttling & analytics)
- `com.miui.bugreport`, `com.miui.uireporter`

### B. China-Only Assistants, Store, Keyboards & Services
- **XiaoAi & China AI:** `com.miui.voiceassist`, `com.miui.voicetrigger`, `com.xiaomi.mibrain.speech`, `com.xiaomi.aiasst.vision`, `com.miui.personalassistant` (App Vault `-1` screen)
- **China Store / Quick Apps / Payment / Games:** `com.xiaomi.market` *(only if Play Store / Aurora is already installed)*, `com.miui.hybrid` (Quick Apps), `com.miui.yellowpage`, `com.xiaomi.payment`, `com.xiaomi.gamecenter.sdk.service`, `com.xiaomi.migameservice`, `com.miui.thirdappassistant`, `com.xiaomi.shop`, `com.xiaomi.vipaccount`
- **Chinese IMEs *(verify Gboard/Laban Key is enabled first!)*:** `com.sohu.inputmethod.sogou.xiaomi`, `com.baidu.input_mi`, `com.iflytek.inputmethod.miui`

### C. Redundant System Media / Preloaded Utilities (Confirm Optional Office/Cloud Apps)
- `com.android.browser` (China stock browser with ads — keep user's Chrome/Vivaldi/Brave)
- `com.miui.player` (Mi Music), `com.miui.video` (Mi Video) — check `settings list secure | grep miui_home_hide_app_list` to see if user already hid them
- `com.miui.cleanmaster` (Ad-Supported Cleaner, sits in privileged `standby-bucket=5` by default)
- *Optional (ask user):* `com.miui.huanji` (Mi Mover), `com.miui.newmidrive` (Mi Drive), `cn.wps.moffice_eng.xiaomi.lite`, `com.microsoft.office.officehubrow`
- *Optional OTA lock (only when user wants to freeze HyperOS version):* `com.android.updater` + `settings put global ota_disable_automatic_update 1`

---

## 4. HyperOS Doze Whitelist, Tiered `appops` & System Tweaks

1. **Generate `rollback_<device>_<YYYYMMDD>.bat` BEFORE Phase 2:**
   - Include `cmd package install-existing --user 0 <pkg>` + `pm enable --user 0 <pkg>` for every Table 1 package, plus `deviceidle whitelist +<pkg>`, `appops` restore, and `settings` restore.
2. **Clean HyperOS Doze Whitelist Abuse (`dumpsys deviceidle`):**
   - HyperOS pre-whitelists bloatware against Deep Doze (and leaves uninstalled/disabled package names in `Whitelist user apps`). Remove verified non-essential entries:
     `dumpsys deviceidle whitelist -com.xiaomi.gamecenter.sdk.service`
     `dumpsys deviceidle whitelist -com.miui.player`
     `dumpsys deviceidle whitelist -com.miui.miservice`
     `dumpsys deviceidle whitelist -com.miui.greenguard`
     `dumpsys deviceidle whitelist -com.xiaomi.metoknlp` *(China network location wakelock source)*
3. **Close Both `appops` Background Gates:**
   - Note: HyperOS UI "Restrict background activity" sets `RUN_ANY_IN_BACKGROUND ignore` and `bucket=40 (rare)`, leaving `RUN_IN_BACKGROUND` unset and sparing `bucket=45 (restricted)`.
   - **Hard Lock** (e-commerce/games/heavy hogs like Shopee, Facebook, TikTok, offline games):
     `cmd appops set <pkg> RUN_IN_BACKGROUND ignore`
     `cmd appops set <pkg> RUN_ANY_IN_BACKGROUND ignore`
     `am set-standby-bucket <pkg> restricted`
     `am force-stop <pkg>`
   - **Light Balance** (instant messaging/VoIP like Zalo, Telegram, Messenger):
     `cmd appops set <pkg> RUN_IN_BACKGROUND ignore`
     `cmd appops set <pkg> RUN_ANY_IN_BACKGROUND allow`
     `am set-standby-bucket <pkg> working_set` *(never `restricted`, so FCM/calls arrive immediately)*
4. **HyperOS System Settings & Post-Cleanup Compile:**
   - Check ZRAM vs NAND Memory Extension (`dumpsys meminfo` + `persist.miui.extm.enable`): pure RAM ZRAM is fast and healthy; avoid NAND flash Memory Extension if UFS wear/stutter occurs.
   - Disable background scanning & error telemetry:
     `settings put global mobile_data_always_on 0`
     `settings put global wifi_scan_always_enabled 0`
     `settings put global wifi_wakeup_enabled 0`
     `settings put global send_action_app_error 0`
     `settings put secure send_action_app_error 0`
   - Optional snappy animations (if not already `0.5`): `window_animation_scale`, `transition_animation_scale`, `animator_duration_scale` → `0.5`.
   - Run `cmd package compile -m speed-profile -a`, `dumpsys batterystats --reset`, and `adb -s <SERIAL> reboot` *(note: Wireless Debugging auto-disables on reboot on HyperOS unless connected over USB; warn the user before rebooting if on Wi-Fi-only ADB!)*.
   - Verify post-reboot `MemAvailable`, `SwapFree`, `private_dns_specifier`, and zero regressions.
