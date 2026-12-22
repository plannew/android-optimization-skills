# Natural Android UI Control Patterns (ADB)

## 1. The Observe → Act → Verify Loop

Never blind-tap hardcoded coordinates across different devices or screen states. Always:
1. **Observe state** (`state` + `dump`, or `screenshot` if XML lacks clickable labels).
2. **Resolve target** from live `bounds="[x1,y1][x2,y2]"` center `((x1+x2)/2, (y1+y2)/2)`.
3. **Act naturally** (tap, proportional swipe 250–450 ms, wait for transition).
4. **Verify** the next screen (`dump` / `state`) before continuing.

## 2. Screen Wake & Lock Guard

UI dumps and `input tap` fail or act on the lockscreen if the screen is asleep or locked:
- Check `mWakefulness=` (`Awake` vs `Dozing`/`Asleep`) and `isStatusBarKeyguard=` / `mDreamingLockscreen=`.
- If asleep: send `key -Key wakeup`.
- If PIN/biometric locked (`Keyguard` active): ask the user to unlock on the device rather than guessing credentials.

## 3. When `uiautomator dump` Isn't Enough

`uiautomator dump` can fail or return sparse containers in:
- **Flutter / Unity / Canvas / Game / WebView** views without accessibility labels.
- **`FLAG_SECURE`** screens (banking, password managers, DRM video) — both `uiautomator` and `screencap` are blocked by Android security; ask the user to act manually.
- **Animating transitions** (`ERROR: could not get idle state`): wait 1–2s (`-Action wait`) and retry.

When XML lacks nodes on a non-secure screen, take a `screenshot`, inspect the visual layout via `read_file`, compute relative coordinates from `wm size`, and tap/swipe.

## 4. Typing Text & Vietnamese / Unicode Caveats

- `adb shell input text "..."` only sends **ASCII** reliably (`spaces` must be encoded as `%s`; shell metacharacters must be escaped — `adb_ui.ps1 -Action type` handles this automatically).
- **Non-ASCII / Vietnamese with diacritics:** `input text` drops or corrupts Unicode characters. Options:
  1. Type ASCII/unaccented search keywords and tap the autocomplete suggestion on screen.
  2. If frequent Unicode entry is required, install/switch to **ADBKeyBoard** (`ime set com.android.adbkeyboard/.AdbIME` + `am broadcast -a ADB_INPUT_TEXT --es msg "..."`) and restore Gboard afterward (`ime set com.google.android.inputmethod.latin/.LatinIME`).
  3. On Android 11+, copy/paste via UI or share intent (`am start -a android.intent.action.SEND -t text/plain --es android.intent.extra.TEXT "..."`).

## 5. Useful Direct Intents (Skip Deep Menu Navigation)

| Target | ADB `am start` Command |
|---|---|
| App Info (Disable / Force Stop / Permissions) | `am start -W -a android.settings.APPLICATION_DETAILS_SETTINGS -d package:<pkg>` |
| System Settings | `am start -a android.settings.SETTINGS` |
| Wi-Fi Settings | `am start -a android.settings.WIFI_SETTINGS` |
| Developer Options | `am start -a android.settings.APPLICATION_DEVELOPMENT_SETTINGS` |
| Battery / Optimization | `am start -a android.settings.BATTERY_SAVER_SETTINGS` |
| Open URL in browser | `am start -a android.intent.action.VIEW -d "https://example.com"` |

## 6. Wireless ADB (When Cable Is Uncomfortable)

1. With USB connected: `adb -s <SERIAL> tcpip 5555`
2. Find Wi-Fi IP: `adb -s <SERIAL> shell ip -f inet addr show wlan0`
3. Connect: `adb connect <IP>:5555` (then lock `-s <IP>:5555` for subsequent commands).
4. Return to USB-only mode when done: `adb -s <IP>:5555 usb`.
