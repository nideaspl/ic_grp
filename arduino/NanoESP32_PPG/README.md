# Nano ESP32 BLE integration

This folder includes a BLE playback sketch that embeds the 180 intensity
values from `PPG_Fluorescence_Data/Data Collection/Participant 1/Data array -
Fluorescence vs time.txt`. It sends the first value when a phone connects, then
one value every three seconds, completing the dataset in about nine minutes.
The elapsed-time column is printed to USB serial for reference; the app
timestamps each received value in UTC. The dataset has no photodiode voltages,
so those packet fields are marked unavailable. To run it, connect the Nano
ESP32 over USB, then from the repository root compile and upload:

```sh
arduino-cli compile --fqbn arduino:esp32:nano_nora arduino/NanoESP32_PPG
arduino-cli upload -p /dev/cu.usbmodemE8F60AD377782 \
  --fqbn arduino:esp32:nano_nora arduino/NanoESP32_PPG
```

The dataset is embedded in `fluorescence_data.h`, so no SD card or filesystem
upload is required. To use live sensor readings instead, keep your existing
sensor loop and call `ble_init()` once in `setup()`, then
`ble_send(volts0, volts1, norm_val)` each time you sample. The sensor/helper
headers from that project are not present in this workspace.

The board advertises as `PPG-NanoESP32`. The phone scans for service
`7d2a0001-9c31-4f41-9b7c-5f37d10a1000` and subscribes to characteristic
`7d2a0002-9c31-4f41-9b7c-5f37d10a1000`.

Each notification is a 16-byte little-endian packet:

| Byte offsets | Type | Value |
| --- | --- | --- |
| 0–3 | `uint32` | Sample sequence number |
| 4–7 | IEEE-754 `float32` | Photodiode 0 voltage, or NaN if unavailable |
| 8–11 | IEEE-754 `float32` | Photodiode 1 voltage, or NaN if unavailable |
| 12–15 | IEEE-754 `float32` | Dataset intensity / `norm_val` |

The playback stops after all 180 samples; resetting the board starts it again.
The header resumes advertising after a disconnect.
