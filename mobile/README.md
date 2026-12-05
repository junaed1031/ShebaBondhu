# ShebaBondhu Mobile App (Flutter)

Patient, Guardian, and Doctor mobile client for ShebaBondhu.

---

## Prerequisites

- Flutter SDK (3.13+)
- Android Studio / Android SDK
- Running backend instance (`backend/` FastAPI server)

Make sure the FastAPI backend is running and listening on all network interfaces:
```powershell
cd ..\backend
.\.venv\Scripts\python -m uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
```

---

## How to Run the Mobile App

The API endpoint is configured at build/run time via `--dart-define=API_BASE_URL=...`. Choose one of the three setup options below:

### Option 1: Android Emulator
The Android emulator routes `10.0.2.2` directly to your development host machine's `127.0.0.1`.
```powershell
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000
```
*(This is also the built-in default in `AppConfig.apiBaseUrl` if omitted).*

---

### Option 2: Real Android Phone via USB Cable (`adb reverse`)
This is the recommended setup for testing on physical hardware. Connecting the phone via USB and running `adb reverse` allows the phone to access your computer's localhost port directly through the USB cable.

1. Enable **USB Debugging** on your phone (Developer Options).
2. Connect your phone via USB and verify it is detected:
   ```powershell
   adb devices
   ```
3. Forward port 8000 from the phone to your computer:
   ```powershell
   adb reverse tcp:8000 tcp:8000
   ```
4. Run the app pointing to `localhost:8000`:
   ```powershell
   flutter run --dart-define=API_BASE_URL=http://localhost:8000
   ```

---

### Option 3: Real Android Phone over Local Wi-Fi
If you are testing wirelessly, both your computer and phone must be connected to the same Wi-Fi network.

1. Find your computer's local IP address on Windows:
   ```powershell
   ipconfig
   ```
   Look for the `IPv4 Address` under your active Wi-Fi adapter (e.g. `192.168.1.105`).

2. Verify that Windows Firewall allows incoming connections on port 8000, or allow Python/uvicorn through the firewall.

3. Run the app with your computer's local IP address:
   ```powershell
   flutter run --dart-define=API_BASE_URL=http://192.168.1.105:8000
   ```

---

## Testing & Quality Checks

Run all widget and unit tests:
```powershell
flutter test
```

Run static analysis:
```powershell
dart analyze lib
```

---

## 🔋 Battery Optimization and Medicine Reminders (OEM Whitelisting)

Certain Android device manufacturers (notably **Xiaomi / Redmi / Poco**, **Oppo / Realme**, **Vivo / iQOO**, and **Samsung**) use custom Android forks (MIUI/HyperOS, ColorOS, FuntouchOS, One UI) with aggressive proprietary battery management. These background killers can freeze apps, cancel exact alarms (`AlarmManager`), or drop local notifications when the phone is locked or enters deep sleep.

To ensure medicine reminders fire reliably and on time, users on these devices should whitelist ShebaBondhu:

### 1. Disable Battery Optimization (Unrestricted Background Execution)
- Go to **Settings > Apps > ShebaBondhu > Battery** (or **App Battery Usage**).
- Change the setting from *Optimized* to **Unrestricted** (or **No restrictions / Don't optimize**).

### 2. Enable Autostart (Xiaomi, Oppo, Vivo)
- **Xiaomi (MIUI / HyperOS):** **Settings > Apps > Manage Apps > ShebaBondhu > Autostart** &rarr; toggle **ON**. In app info, also set **Battery saver** to **No restrictions**.
- **Oppo / Realme (ColorOS):** **Settings > Apps > App Management > ShebaBondhu > Battery usage** &rarr; toggle on **Allow background activity** and **Allow auto-launch**.
- **Vivo / iQOO (FuntouchOS):** **Settings > Battery > High background power consumption** &rarr; enable **ShebaBondhu**. Also enable **Autostart** in **Settings > Applications > Autostart**.

### 3. Prevent Samsung Sleeping Apps from Disabling Reminders
- **Samsung (One UI):** Go to **Settings > Battery and device care > Battery > Background usage limits**.
- Ensure ShebaBondhu is **not** in *Sleeping apps* or *Deep sleeping apps*.
- Add ShebaBondhu to **Never sleeping apps**.

### 4. Lock ShebaBondhu in Recent Apps (Task Switcher)
- Open the multi-tasking / recent apps switcher.
- Long-press or pull down on the ShebaBondhu preview card and tap the **Lock** icon to prevent the system memory manager from killing the process on clear-all.

### 5. Allow Exact Alarms (Android 12+)
- On Android 12+ (API 31+), exact timing requires the `SCHEDULE_EXACT_ALARM` permission.
- If disabled, the app falls back to inexact alarm mode and displays a warning banner in the **Medicines** tab. Tap **Open Settings** on that banner to enable **Allow setting alarms and reminders** in **Settings > Apps > Special app access > Alarms & reminders**.

For detailed device-specific walkthroughs and manufacturer quirks, visit [dontkillmyapp.com](https://dontkillmyapp.com).

---

## 🎤 Voice Input (`speech_to_text`) — Device & Android Version Test Results

Chat voice input uses `speech_to_text` (`^7.5.0`) with `RECORD_AUDIO`, `android.speech.RecognitionService` intent query, `SpeechToText.androidNoBluetooth`, `bn_BD` when the app language is Bangla and supported by the device, and `en_US` / typing fallback otherwise.

### Manual Test Matrix (Update with `works` / `does not work` after testing on each device)

| Device / Target | Android Version | English (`en_US`) | Bangla (`bn_BD`) | Permission & Open Settings | Typing Fallback | Status & Notes |
|---|---|---|---|---|---|---|
| Android Emulator (`Medium_Phone_API_37.0`) | Android 17 / API 37 | Not verified (emulator blocked) | Not verified (emulator blocked) | Not verified (emulator blocked) | Not verified (emulator blocked) | Host C: drive had `6921 MB` free vs `12288 MB` required for AVD userdata partition (`flutter build apk --debug` succeeded). |
| Physical Device 1 *(fill model, e.g. Pixel / Stock)* | Android 14 / 15 | *(works / does not work)* | *(works / does not work)* | *(works / does not work)* | *(works / does not work)* | Verify Google app speech recognition & `bn_BD` support. |
| Physical Device 2 *(fill model, e.g. Samsung One UI)* | Android 13 / 14 | *(works / does not work)* | *(works / does not work)* | *(works / does not work)* | *(works / does not work)* | Check whether Samsung Speech vs Google Speech Engine is default. |
| Physical Device 3 *(fill model, e.g. Xiaomi / Redmi)* | Android 12 / 13 / 14 | *(works / does not work)* | *(works / does not work)* | *(works / does not work)* | *(works / does not work)* | Verify Google app is enabled and `bn_BD` pack is installed. |

### Notes for Physical Android Testing
- **If Bangla (`bn_BD`) reports unavailable:** On Android 13+, `speech_to_text.locales()` queries on-device supported languages via `SpeechRecognizer.isOnDeviceRecognitionAvailable`. Open **Settings > System > Languages & input > Speech / Voice input (Google)** and download **বাংলা (বাংলাদেশ)** if supported on the device; otherwise the app displays *"Bangla voice input is not available on this phone, please type"* and keeps typing enabled.
- **If speech recognition fails immediately on an emulator or OEM phone:** Ensure the **Google** app (`com.google.android.googlequicksearchbox`) is installed, enabled, and granted Microphone permission.

---

## 💊 Notification "Taken" Action & 15-Minute Follow-up — Device & Android Version Test Results

Medicine reminders and `dose_prealert` push notifications use `flutter_local_notifications` (`23.0.0`) with `AndroidNotificationAction` (`ActionBroadcastReceiver`), a top-level `@pragma('vm:entry-point')` background handler (`notificationTapBackground`), generic short notification text, and a +15 minute local follow-up reminder (automatically cancelled when the dose is marked taken).

### Manual Test Matrix (Update with `works` / `does not work` after testing on each device)

| Device / Target | Android Version | Local Reminder "Taken" (Background) | `dose_prealert` "Taken" (Background) | +15 min Follow-up & Auto-Cancel | `TOO_EARLY` / Offline Keeps Notification | Later-Day Action Opens App | Status & Notes |
|---|---|---|---|---|---|---|---|
| Local Dev Environment (Unit/Widget + APK Build) | N/A | Verified in unit tests | Verified in unit tests | Verified in unit tests | Verified in unit tests | Verified in unit tests | No physical Android phone connected via USB (`flutter devices` showed Windows, Chrome, Edge only). |
| Physical Device 1 *(fill model, e.g. Pixel / Stock)* | Android 14 / 15 | *(works / does not work)* | *(works / does not work)* | *(works / does not work)* | *(works / does not work)* | *(works / does not work)* | Test with app swiped away (terminated) + `POST_NOTIFICATIONS` and `SCHEDULE_EXACT_ALARM` granted. |
| Physical Device 2 *(fill model, e.g. Samsung One UI)* | Android 13 / 14 | *(works / does not work)* | *(works / does not work)* | *(works / does not work)* | *(works / does not work)* | *(works / does not work)* | Ensure ShebaBondhu is in **Never sleeping apps** and battery is **Unrestricted**. |
| Physical Device 3 *(fill model, e.g. Xiaomi / Redmi / Oppo / Vivo)* | Android 11 / 12 / 13 | *(works / does not work)* | *(works / does not work)* | *(works / does not work)* | *(works / does not work)* | *(works / does not work)* | Verify **Autostart** is enabled so `ActionBroadcastReceiver` can start the background isolate when killed. |

### Notes for Physical Android Testing
- **Background isolate & `ActionBroadcastReceiver`:** When tapping **Taken** on today's reminder or `dose_prealert`, `showsUserInterface: false` and `cancelNotification: false` keep the notification visible until `POST /medicines/doses` returns 2xx. If there is no signed-in user, the backend returns `422 TOO_EARLY` (outside `DOSE_EARLY_WINDOW`), or the device is offline, the notification stays in the tray.
- **Later-day reminders:** Reminders scheduled for future days do not have a `dose_log_id`, so tapping their **Taken** action (`showsUserInterface: true`) opens the app directly instead of calling the API.
- **FCM `dose_prealert` in background/terminated state:** Because the backend sends an FCM `notification` block alongside `data` (`type: dose_prealert`, `dose_log_id`), Android may also display the system FCM notification alongside the local actionable `dose_prealert` notification when the app is in the background or terminated.


