# Field Notes

Flutter app for receiving intensity measurements from an Arduino Nano ESP32
over Bluetooth Low Energy (BLE), recording events, and sharing sessions.

## Use

1. The [`arduino/NanoESP32_PPG`](arduino/NanoESP32_PPG) folder contains a BLE
   sketch that replays the fluorescence intensity data every three seconds,
   with source times spaced at about one minute on the chart. The data is
   embedded in the sketch folder; no SD card is needed.
2. Power the board and allow Bluetooth access when prompted on the iPhone.
3. In Field Notes, start data collection and tap **Scan for NanoESP32**.
   Select `NanoESP32` to connect.
4. The chart plots intensity; each received value is saved with its receive-
   time UTC timestamp. This dataset has no photodiode voltage readings. Use
   **Event** to timestamp a note, then stop the session to save it.
5. Select a saved session to share it as JSON or CSV.

The app is a BLE central and the Nano ESP32 is the BLE peripheral. The ESP32
streams the embedded values; the iPhone app does not read the TXT file.

### Real sensor

The [`fluorescence`](fluorescence) folder holds the PlatformIO firmware for the
real board (ADS1115 photodiodes + MAX30101 pulse sensor). It uses the same BLE
service and packet, so the app connects to it the same way:

- Fluorescence: one point per LED on/off cycle (about every 20 s). The source
  time is NaN, so points use the phone's clock; `volts0`/`volts1` are each
  photodiode's LED-on minus LED-off signal.
- Pulse: heart rate, infrared (IR) and red readings update live every 200 ms.
  One sample a second is saved with the recording, shown as a heart-rate
  chart, and exported (JSON `pulseSamples`; CSV rows of type `pulse` with
  `heart_rate_bpm`, `ir_counts` and `red_counts`).

## BLE packet

Service UUID: `7d2a0001-9c31-4f41-9b7c-5f37d10a1000`  
Measurement characteristic UUID: `7d2a0002-9c31-4f41-9b7c-5f37d10a1000`

Notifications contain 20 little-endian bytes: a `uint32` sequence number,
then four IEEE-754 `float32` values (source elapsed seconds, `volts0`,
`volts1`, and intensity/`norm_val`). The voltage values may be NaN when the
source dataset has no voltage channels; the app displays them as unavailable.
The source time keeps the chart on the original-minute timeline while the
ESP32 sends values every three seconds.

Pulse characteristic UUID: `7d2a0003-9c31-4f41-9b7c-5f37d10a1000` (real sensor
only; the replay sketch does not have it)

Notifications contain 16 little-endian bytes: a `uint32` sequence number, a
`float32` heart rate in bpm (NaN when no finger is on the sensor, 0 while the
first beats are counted), then `uint32` IR and `uint32` red raw counts.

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
