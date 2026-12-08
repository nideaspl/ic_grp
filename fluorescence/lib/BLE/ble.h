#ifndef __BLE_H
#define __BLE_H

#include <Arduino.h>

/*
    BLE link to the Field Notes mobile app (github.com/nideaspl/ic_grp).

    The app only lists devices that advertise SERVICE_UUID, then subscribes to
    CHARACTERISTIC_UUID_TX. The UUIDs and the packet layout below must stay in step
    with the app's lib/ble_protocol.dart (and with arduino/NanoESP32_PPG/ble.h, the
    replay simulator in the same repo). In the app the class is called
    PpgBleMeasurement, but it carries these fluorescence values.

    Fluorescence packet: 20 bytes, little-endian, one per completed LED on/off cycle
        0   uint32  sequence number, +1 per packet (the app counts gaps as missed packets)
        4   float   source elapsed seconds: always NaN, so the app stamps each point with
                    the phone's clock (live data, events drawn at true time)
        8   float   PD0 signal, V: LED-on average minus LED-off average (ADS1115 AIN0)
        12  float   PD1 signal, V: same for AIN1
        16  float   normalised intensity = PD0 signal / PD1 signal (must be finite)

    PPG packet: 16 bytes, little-endian, every loop (200 ms) while the sensor is online.
    The app does not read this characteristic yet.
        0   uint32  sequence number
        4   float   heart rate, bpm (NaN = no finger, 0 = finger but no beats counted yet)
        8   uint32  IR raw counts
        12  uint32  red raw counts
*/

#define BLE_DEVICE_NAME             "NanoESP32"
#define SERVICE_UUID                "7d2a0001-9c31-4f41-9b7c-5f37d10a1000"
#define CHARACTERISTIC_UUID_TX      "7d2a0002-9c31-4f41-9b7c-5f37d10a1000"  // fluorescence (read/notify)
#define CHARACTERISTIC_UUID_PPG_TX  "7d2a0003-9c31-4f41-9b7c-5f37d10a1000"  // PPG (read/notify)

#define BLE_FLUO_PACKET_SIZE 20
#define BLE_PPG_PACKET_SIZE  16

void ble_init();
void ble_send(float pd0_signal, float pd1_signal, float norm_val);
void ble_send_ppg(bool finger, float bpm, uint32_t ir, uint32_t red);
void ble_poll(void);

#endif
