#include <Arduino.h>
#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEUtils.h>
#include <BLE2902.h>
#include <math.h>
#include <string.h>

#include "ble.h"

static BLEServer *pServer = NULL;
static BLECharacteristic *pTxCharacteristic = NULL;     // fluorescence data
static BLECharacteristic *pPpgCharacteristic = NULL;    // PPG data (separate so the streams don't mix)
static volatile bool deviceConnected = false;
static volatile bool restartAdvertising = false;
static uint32_t fluoSequence = 0;
static uint32_t ppgSequence = 0;


// Track the connection; advertising stops on connect, so restart it (in ble_poll) after a disconnect
class MyServerCallbacks : public BLEServerCallbacks {
    void onConnect(BLEServer *pServer) {
        deviceConnected = true;
    }

    void onDisconnect(BLEServer *pServer) {
        deviceConnected = false;
        restartAdvertising = true;
    }
};


static BLECharacteristic *create_notify_characteristic(BLEService *service, const char *uuid, size_t packetSize) {
    BLECharacteristic *c = service->createCharacteristic(
        uuid,
        BLECharacteristic::PROPERTY_READ | BLECharacteristic::PROPERTY_NOTIFY
    );
    c->addDescriptor(new BLE2902());    // the phone writes this descriptor to switch notifications on

    uint8_t zeros[BLE_FLUO_PACKET_SIZE] = {0};
    c->setValue(zeros, packetSize);
    return c;
}


void ble_init() {
    BLEDevice::init(BLE_DEVICE_NAME);
    pServer = BLEDevice::createServer();
    pServer->setCallbacks(new MyServerCallbacks());

    BLEService *pService = pServer->createService(SERVICE_UUID);
    pTxCharacteristic = create_notify_characteristic(pService, CHARACTERISTIC_UUID_TX, BLE_FLUO_PACKET_SIZE);
    pPpgCharacteristic = create_notify_characteristic(pService, CHARACTERISTIC_UUID_PPG_TX, BLE_PPG_PACKET_SIZE);
    pService->start();

    BLEAdvertising *pAdvertising = pServer->getAdvertising();
    pAdvertising->addServiceUUID(SERVICE_UUID);     // the app's scan filters on this service
    pAdvertising->setScanResponse(true);            // name goes in the scan response: no room beside a 128-bit UUID
    pAdvertising->start();
}


// Send one fluorescence measurement (one completed LED cycle) to the app
void ble_send(float pd0_signal, float pd1_signal, float norm_val) {
    if (!deviceConnected || pTxCharacteristic == NULL) return;

    const uint32_t sequence = fluoSequence++;
    const float sourceElapsedSeconds = NAN;     // NaN = app uses the phone's receive time

    uint8_t packet[BLE_FLUO_PACKET_SIZE];
    memcpy(packet + 0,  &sequence,             4);
    memcpy(packet + 4,  &sourceElapsedSeconds, 4);
    memcpy(packet + 8,  &pd0_signal,           4);
    memcpy(packet + 12, &pd1_signal,           4);
    memcpy(packet + 16, &norm_val,             4);

    pTxCharacteristic->setValue(packet, sizeof(packet));
    pTxCharacteristic->notify();
}


// Send the latest PPG values on their own characteristic
void ble_send_ppg(bool finger, float bpm, uint32_t ir, uint32_t red) {
    if (!deviceConnected || pPpgCharacteristic == NULL) return;

    const uint32_t sequence = ppgSequence++;
    const float heartRate = finger ? bpm : NAN;

    uint8_t packet[BLE_PPG_PACKET_SIZE];
    memcpy(packet + 0,  &sequence,  4);
    memcpy(packet + 4,  &heartRate, 4);
    memcpy(packet + 8,  &ir,        4);
    memcpy(packet + 12, &red,       4);

    pPpgCharacteristic->setValue(packet, sizeof(packet));
    pPpgCharacteristic->notify();
}


// Restart advertising after a disconnect so the app can find the board again. Call once per loop.
void ble_poll(void) {
    if (restartAdvertising && pServer != NULL) {
        restartAdvertising = false;
        pServer->startAdvertising();
    }
}
