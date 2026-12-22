# Safe Android Debloater & Background Optimization SOP

## 0. Core Safety Rules

1. **Measure First, Cut Later:** Phase 1 is **100% read-only**. Never disable or restrict a package without baseline evidence (RAM RSS/PSS, CPU %, wakeups/alarms, battery drain, or Doze whitelist).
2. **Isolate & Lock Serial:** Create a dedicated workspace per device and pass `-s <SERIAL>` on every `adb` command.
3. **100% Reversible Before First Edit:** Always generate `rollback_<device>.bat` (restoring `settings`, `deviceidle whitelist`, `appops`, `standby-bucket`, `cmd package install-existing` + `pm enable`) before running Phase 2.
4. **Non-Root Package Actions:**
   - **System apps:** Prefer `pm disable-user --user 0 <pkg>` (cleaner, blocks background services, easily reversible with `pm enable`). Only use `pm uninstall --user 0 <pkg>` if `disable-user` fails and the app causes verified harm.
   - **3rd-party bloat:** `pm uninstall --user 0 <pkg>` or `pm uninstall <pkg>`.
   - **Legacy Android 4.x (API 14–19):** `pm disable-user` throws `SecurityException` for `uid=2000`; use `android4-optimization` (Settings App Info + `uiautomator` tap Disable).

---

## 1. Critical Safety Blocklist (NEVER Disable Blindly)

Even if external lists (e.g. UAD-ng) mark a package `Recommended`, **DO NOT** disable:
- **Modem, IMS/VoLTE/VoWiFi, Carrier & Telephony:**
  - Qualcomm: `org.codeaurora.ims`, `vendor.qti.iwlan`, `vendor.qti.imsrcs`, `com.qualcomm.qti.telephonyservice`, `com.qualcomm.qcrilmsgtunnel`, `com.qualcomm.qti.uceShimService`, `com.qualcomm.qti.cne`, `com.qualcomm.qti.lpa`, `com.qti.dpmserviceapp`
  - Tensor/Exynos: `com.shannon.imsservice`, `com.shannon.rcsservice`, `com.google.android.grilservice`
  - Core: `*euicc*`, `*nfc*`, `*carrierconfig*`, `com.android.phone`, `com.android.providers.telephony`, `*permissioncontroller*`, `com.android.hbmsvmanager`
- **Core UI, Input & GMS:** `com.android.systemui`, launcher, active keyboard (e.g. `com.google.android.inputmethod.latin`), `com.google.android.gms`, `com.android.vending`.
- **User-Critical Apps:** Banking, national ID (VNeID), medical, security cameras (DMSS, KBVISION, Reolink, Imou, Ezviz), Private DNS settings.
- **Known OEM Traps:**
  - **Pixel:** Keep `com.google.android.turboadapter` (battery graph) & `com.google.SSRestartDetector` (modem stability).
  - **Motorola:** Keep `com.motorola.android.systemui.overlay.*`, `com.motorola.launcher3`, `com.motorola.slpc_sys`, `com.google.android.overlay.modules.healthfitness.forframework`. Do NOT `disable-user` `com.motorola.mobiledesktop` / `.core` (causes video lockscreen crash — restrict via `appops` instead).
  - **Nokia / HMD / Evenwell:** Keep `com.evenwell.bokeheditor` (Nokia Camera portrait mode) and `com.evenwell.whitebalance` (PureDisplay color). Telemetry like `PowerMonitor`, `AprUploadService`, `autoregistration`, `custmanager`, `stbmonitor`, `pushagent`, `batteryprotect`, `qti.qdma` are safe to disable after baseline check.

---

## 2. Three-Phase Execution Workflow

### Phase 1: Static + Dynamic Audit (Read-Only)
Run `scripts/adb_debloat_audit.ps1 -OutDir "<device_dir>"` and inspect:
- **RAM / ZRAM:** `MemAvailable`, `SwapTotal`/`SwapFree`, top processes in `meminfo`.
- **Battery / Wakeups / Doze:** `batterystats` drain & wakeups, `alarm` top culprits (`Mqtt_Wakeup`, `AdsTracking`, `WifiConnectivityManager`), `deviceidle` whitelist abuse.
- **Settings:** `mobile_data_always_on`, `wifi_scan_always_enabled`, `wifi_wakeup_enabled`, `send_action_app_error`.
- **Present 3-table plan** (Table 1: `disable-user`/`uninstall`; Table 2: Tiered `appops` + Doze whitelist removal; Table 3: System settings + ART compile + reboot) and **wait for user approval**.

### Phase 2: Tiered Execution & Post-Reboot Check
1. Create `rollback_<device>.bat`.
2. **Doze Whitelist:** `dumpsys deviceidle whitelist -<bloat_pkg>`
3. **Tiered Background Restriction (Table 2):**
   - **Keep Untouched (100%):** Banking, VNeID, security cameras needing instant motion alerts.
   - **Light Balance (VoIP / Chat needing instant push & calls — Zalo, Messenger, Telegram):**
     - **ONLY** `cmd appops set <pkg> RUN_IN_BACKGROUND ignore`
     - **NEVER** set `RUN_ANY_IN_BACKGROUND ignore` or `restricted` bucket (preserves FCM push).
   - **Hard Lock (Heavy background hogs — Facebook, Shopee, OneDrive, carrier bloat):**
     - `cmd appops set <pkg> RUN_IN_BACKGROUND ignore`
     - `cmd appops set <pkg> RUN_ANY_IN_BACKGROUND ignore`
     - `am set-standby-bucket <pkg> restricted`
     - `am force-stop <pkg>`
4. **Disable / Uninstall Bloatware (Table 1):** Run `pm disable-user --user 0 <pkg>` and log every result (`Success` vs `Cannot disable`).
5. **System Tweaks & Reboot (Table 3):**
   - `settings put global mobile_data_always_on 0`
   - `settings put global wifi_scan_always_enabled 0`
   - `settings put global wifi_wakeup_enabled 0`
   - `settings put global send_action_app_error 0`
   - `dumpsys batterystats --reset`
   - `cmd package compile -m speed-profile -a` (optional, speeds up app launch after cleanup)
   - `adb -s <SERIAL> reboot`
6. **Verify 3–5 min after reboot:** Re-run audit, confirm `MemAvailable`, CPU idle, IMS/SIM connectivity, and zero regressions.

### Phase 3: Overnight / Real-World Verification (Read-Only)
After 7–9 hours of screen-off idle (without resetting batterystats):
- Measure screen-off drain (`%/hr`, `mAh/hr`) and `% Deep Doze`.
- Confirm restricted/disabled bloatware shows `0 wakeups / 0 mAh`, while lightly balanced chat apps still receive instant calls/FCM messages.
