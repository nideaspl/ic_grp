# Field Notes — Wearable Fluorescence & PPG Monitoring

**From optical sensor signals to interpretable, shareable experimental recordings.**

A mobile data-acquisition application and embedded sensing prototype developed as part of the **MRes Medical Robotics and Image-Guided Intervention** group project at **Imperial College London (2026)**.

The wider project explores wearable fluorescence sensing for non-invasive gut assessment. Field Notes connects an Arduino Nano ESP32 to a Flutter mobile application, providing a unified interface for visualising fluorescence measurements, recording photoplethysmography (PPG) readings, annotating experiments and exporting data for further analysis.

**Flutter / Dart · Arduino ESP32 / C++ · Bluetooth Low Energy · Optical sensing · Biomedical signal analysis**

[Group project presentation (PDF)](SURG7006%20Group%20Pres%20Final.pdf)

> **Research prototype:** This is an academic engineering project, not a clinically validated diagnostic or patient-monitoring device.

## Features

| Capability | Implementation |
| --- | --- |
| Wireless acquisition | BLE scanning, connection management and characteristic notifications |
| Fluorescence monitoring | Live normalised intensity plot and two photodiode voltage channels, when available |
| Signal analysis | Automatic peak intensity, time to peak and trapezoidal area under the curve (AUC) up to the peak |
| Pulse monitoring | Live heart-rate estimate and raw infrared/red optical counts from the MAX30101 |
| Session management | UTC timestamps, experimental event annotations, saved recordings and recording previews |
| Data export | JSON and CSV sharing through the operating system |
| Reliability | Binary packet validation, sequence-number-based missing-packet tracking and handling of unavailable readings |
| Reproducible demo | Embedded 180-point fluorescence dataset replayed over the same BLE measurement interface |

## System architecture

```mermaid
flowchart LR
    A["Fluorescence\nPhotodiodes + ADS1115"] --> C["Arduino Nano ESP32"]
    B["PPG\nMAX30101"] --> C
    R["Replay firmware\nEmbedded dataset"] -. alternative .-> D["BLE GATT notifications"]
    C --> D
    D --> E["Flutter mobile app\nPacket decoding + validation"]
    E --> F["Live charts + signal metrics"]
    E --> G["Session storage + event log"]
    G --> H["CSV / JSON export"]
```

The mobile application acts as the BLE **central**, and the ESP32 acts as the **peripheral**. The same fluorescence packet format is used for the real prototype and the dataset replay sketch, so the application can be exercised without the custom optical sensor hardware.

### Two acquisition modes

| | Dataset replay | Live sensing |
| --- | --- | --- |
| Firmware | [Arduino replay sketch](arduino/NanoESP32_PPG/) | [PlatformIO firmware](fluorescence/) |
| Hardware | Arduino Nano ESP32 | Nano ESP32, ADS1115 photodiode interface and MAX30101 |
| Fluorescence transmission | One sample every 3 seconds | One result per LED on/off cycle (approximately 20 seconds) |
| Chart time | Original source timeline (approximately one-minute intervals) | Phone receive time |
| Photodiode channels | Unavailable | LED-on minus LED-off signal for each channel |
| Pulse measurements | Not provided | Live estimates and raw optical counts |

The replay sketch embeds 180 fluorescence intensity samples and completes playback in approximately nine minutes. No SD card or separate dataset transfer is needed. Reset the board to restart the dataset.

In the live firmware, the fluorescence and PPG subsystems use separate I²C buses. The PPG processing task acquires at 100 Hz, while BLE pulse notifications are sent approximately every 200 ms. The app displays incoming values and retains approximately one pulse sample per second during recording.

## Signal processing and session data

Field Notes calculates three descriptive fluorescence metrics as a recording progresses:

- **Peak intensity:** the maximum recorded normalised intensity.
- **Time to peak:** elapsed minutes from the first measurement to the first occurrence of the maximum.
- **AUC to peak:** trapezoidal integration of the observed intensity curve up to its peak, expressed in intensity × minutes.

When source elapsed time is present, these metrics use it rather than the BLE arrival interval. For live measurements without source time, the phone's clock is used instead. Every received fluorescence measurement also retains its UTC receive timestamp.

For pulse recordings, the app displays a heart-rate chart and calculates average, minimum and maximum heart rate from positive, available estimates. Missing heart-rate estimates and initial zero values are excluded from that summary.

Recordings are stored locally using SharedPreferences. Users can annotate a session through the **Event** control, revisit it after recording, and share it using the native share interface.

### Export formats

- **JSON:** structured session metadata, fluorescence points, events, computed metrics and `pulseSamples`.
- **CSV:** summary, measurement, event and pulse rows, using a shared schema with UTC timestamps, intensity, photodiode voltages, peak metrics, AUC and PPG fields.

Missing values are kept distinct from measured zeros. Raw experimental recordings should only be shared with appropriate permission.

## Getting started

### 1. Run the Flutter application

Requirements:

- Flutter SDK with Dart compatible with the [pubspec](pubspec.yaml) constraint (`^3.13.5`).
- A physical BLE-capable mobile device for sensor testing.
- For iOS, Xcode and the usual Flutter iOS development/signing setup. The project targets iOS 15.0.

```bash
git clone https://github.com/nideaspl/ic_grp.git
cd ic_grp
flutter pub get
flutter run
```

The iOS configuration requests Bluetooth permission through `NSBluetoothAlwaysUsageDescription`. Android scan/connect permissions are declared in the manifest; the original documented workflow uses an iPhone.

### 2. Choose a firmware mode

**Replay mode (recommended for a software demonstration)**

Open [NanoESP32_PPG.ino](arduino/NanoESP32_PPG/NanoESP32_PPG.ino) in the Arduino IDE, select the Arduino Nano ESP32 board and upload the sketch over USB. Alternatively, follow the [Arduino CLI instructions](arduino/NanoESP32_PPG/README.md), replacing the example serial port with your own device's port.

**Live sensor mode**

Open the [fluorescence](fluorescence/) directory as a PlatformIO project. The configuration targets `arduino_nano_esp32` and defines the optical and pulse-sensor subsystem switches and library dependencies.

```bash
cd fluorescence
pio run
# With the correctly assembled prototype connected:
pio run -t upload
```

This mode requires the corresponding optical and PPG hardware, not just an ESP32 board. For adapting the standalone replay BLE header to another sensor project, its external sensor/helper dependencies must be supplied by that project.

### 3. Record an experiment

1. Power the ESP32 and make sure Bluetooth is enabled on the phone.
2. Open Field Notes and start data collection.
3. Tap **Scan for NanoESP32** and select the device.
4. Inspect the live charts, voltage readings and metrics. Pulse readings appear when supported by the firmware.
5. Tap **Event** to add timestamped experimental notes.
6. Stop the session to save it.
7. Select a saved recording to preview it or share it as JSON or CSV.

## BLE protocol

The binary protocol is implemented in [ble_protocol.dart](lib/ble_protocol.dart). All numeric fields use little-endian byte order.

| GATT endpoint | UUID |
| --- | --- |
| Service | `7d2a0001-9c31-4f41-9b7c-5f37d10a1000` |
| Fluorescence measurement | `7d2a0002-9c31-4f41-9b7c-5f37d10a1000` |
| Pulse (real sensor only) | `7d2a0003-9c31-4f41-9b7c-5f37d10a1000` |

### Fluorescence notification — 20 bytes

| Offset | Type | Field |
| --- | --- | --- |
| 0–3 | `uint32` | Sequence number |
| 4–7 | `float32` | Source elapsed seconds |
| 8–11 | `float32` | Photodiode 0 voltage |
| 12–15 | `float32` | Photodiode 1 voltage |
| 16–19 | `float32` | Normalised fluorescence intensity |

Unavailable source times or voltages are encoded as NaN and decoded to null. Intensity must be finite. Sequence numbers are used to identify gaps in received measurements.

### Pulse notification — 16 bytes

| Offset | Type | Field |
| --- | --- | --- |
| 0–3 | `uint32` | Sequence number |
| 4–7 | `float32` | Heart-rate estimate (bpm) |
| 8–11 | `uint32` | Raw infrared counts |
| 12–15 | `uint32` | Raw red counts |

A NaN heart-rate estimate indicates no detected finger; zero denotes initial beat acquisition. The app can operate with fluorescence alone when the pulse characteristic is absent, as in replay mode.

## Repository structure

```text
ic_grp/
├── lib/
│   ├── main.dart                 # Mobile UI, acquisition, metrics and recording
│   └── ble_protocol.dart         # BLE identifiers and packet decoders
├── arduino/NanoESP32_PPG/         # Dataset replay firmware
├── fluorescence/                # Live sensor PlatformIO firmware
├── assets/                      # Optical spectrum files
├── PPG_Fluorescence_Data/         # Experimental data and documentation
├── test/
│   ├── ble_protocol_test.dart     # Binary protocol and invalid input tests
│   └── widget_test.dart           # Metrics, storage and UI tests
├── ios/                          # iOS platform configuration
├── android/                      # Android platform configuration
└── SURG7006 Group Pres Final.pdf   # Group project presentation
```

## Development and verification

```bash
flutter test
flutter analyze
```

The repository includes tests covering valid and invalid binary packets, missing values, source-time AUC calculations, recording serialisation, backwards compatibility, heart-rate summaries and the recording export interface.

## Academic context and contributions

Developed as a collaborative engineering project for the MRes in Medical Robotics and Image-Guided Intervention at Imperial College London.

**Xinyi Chen — Mobile software workstream:** Flutter application development, BLE integration, packet decoding, real-time signal visualisation, automated recording metrics, event logging and data export.

The optical hardware, sensing firmware, experimental evaluation and overall project design form part of the wider group effort. See the [project presentation](SURG7006%20Group%20Pres%20Final.pdf) for the broader project context.

---

**Field Notes** · Wearable sensing and biomedical data acquisition · Imperial College London · 2026
