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
