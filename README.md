# Field Notes

Flutter app for receiving intensity measurements from an Arduino Nano ESP32
over Bluetooth Low Energy (BLE), recording events, and sharing sessions.

## Use

1. The [`arduino/NanoESP32_PPG`](arduino/NanoESP32_PPG) folder contains a BLE
   sketch that replays the fluorescence intensity data every three seconds.
   The data is embedded in the sketch folder; no SD card is needed.
2. Power the board and allow Bluetooth access when prompted on the iPhone.
3. In Field Notes, start data collection and tap **Scan for Nano ESP32**.
   Select `PPG-NanoESP32` to connect.
4. The chart plots intensity; each received value is saved with its receive-
   time UTC timestamp. This dataset has no photodiode voltage readings. Use
   **Event** to timestamp a note, then stop the session to save it.
5. Select a saved session to share it as JSON or CSV.

The app is a BLE central and the Nano ESP32 is the BLE peripheral. The ESP32
streams the embedded values; the iPhone app does not read the TXT file.

## BLE packet

Service UUID: `7d2a0001-9c31-4f41-9b7c-5f37d10a1000`  
Measurement characteristic UUID: `7d2a0002-9c31-4f41-9b7c-5f37d10a1000`

Notifications contain 16 little-endian bytes: a `uint32` sequence number,
followed by three IEEE-754 `float32` values (`volts0`, `volts1`, `norm_val`).
The voltage values may be NaN when the source dataset has no voltage channels;
the app then displays them as unavailable.
The provided `ble.h` preserves the `ble_init()` and `ble_send(...)` calls in
the sketch you shared.

The header uses the BLE API bundled with the Arduino ESP32 core. Copy it into
the folder containing your existing Arduino sketch and its sensor/helper
headers. Those project-specific sensor headers are not included in this
Flutter workspace.

## Development

```sh
flutter pub get
flutter run
flutter test
flutter analyze
```

The iOS project targets iOS 15.0 and requests Bluetooth permission through
`NSBluetoothAlwaysUsageDescription`. Android BLE scan/connect permissions are
also declared in the main manifest.
