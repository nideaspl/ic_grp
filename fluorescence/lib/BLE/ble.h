#ifndef __BLE_H
#define __BLE_H

#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEUtils.h>

#define SERVICE_UUID "5d9f680d-aa9a-43d7-9d88-34049e7663e0"
#define CHARACTERISTIC_UUID_RX "b1c2e973-65d0-4349-8dbe-fa4093747d65"
#define CHARACTERISTIC_UUID_TX "bcf0e6da-9d88-4497-bad3-2fc93acb2f78"      // fluorescence (notify)
#define CHARACTERISTIC_UUID_PPG_TX "d182dfa9-3782-4efc-b0a9-868940e3b100"  // PPG (notify)

void ble_init();
void ble_send(float volts0, float volts1, float norm_val);
void ble_send_ppg(bool finger, float bpm, uint32_t ir, uint32_t red);
void ble_poll(void);

#endif

