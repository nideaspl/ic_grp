#include <Arduino.h>
#include "ble.h"

BLEServer *pServer = NULL;
BLECharacteristic *pTxCharacteristic = NULL;     // fluorescence data
BLECharacteristic *pPpgCharacteristic = NULL;    // PPG data (separate so the streams don't mix)
bool deviceConnected = false;
bool oldDeviceConnected = false;


// Custom server callback class to handle device connection and disconnection events (overwrite)
class MyServerCallbacks : public BLEServerCallbacks {
    void onConnect(BLEServer *pServer) {
        deviceConnected = true;
    };

    void onDisconnect(BLEServer *pServer) {
        deviceConnected = false;
    }
};

/* 
    Custom characteristic callback class to handle data
    received from the client and print it to the serial monitor (currently NOT USED) 
*/
class MyCallbacks : public BLECharacteristicCallbacks {
    void onWrite(BLECharacteristic *pCharacteristic) {
        // std::string rxValue = pCharacteristic->getValue(); // Get the value written to the characteristic
        // if (rxValue.length() > 0) {
        //     Serial.print("RX: ");
        //     for (int i = 0; i < rxValue.length(); i++)
        //         Serial.print(rxValue[i]);
        //     Serial.println();
        // }
    }
};

void ble_init() {
    BLEDevice::init("ESP32S3_BLE"); // initialise the BLE device and name it
    pServer = BLEDevice::createServer(); // create the server
    pServer->setCallbacks(new MyServerCallbacks());
    BLEService *pService = pServer->createService(SERVICE_UUID);

    pTxCharacteristic = pService->createCharacteristic(
        CHARACTERISTIC_UUID_TX,
        BLECharacteristic::PROPERTY_NOTIFY
    );

    BLECharacteristic *pRxCharacteristic = pService->createCharacteristic(
        CHARACTERISTIC_UUID_RX,
        BLECharacteristic::PROPERTY_WRITE
    );
    pRxCharacteristic->setCallbacks(new MyCallbacks());

    pPpgCharacteristic = pService->createCharacteristic(
        CHARACTERISTIC_UUID_PPG_TX,
        BLECharacteristic::PROPERTY_NOTIFY
    );

    pService->start();
    pServer->getAdvertising()->start(); // start advertising

    pTxCharacteristic->setValue("BLE initialisation completed");
}


// Send data to the connected BLE client
void ble_send(float volts0, float volts1, float norm_val) {
    if (deviceConnected) {
        char txString[64];
        // snprintf - write formatted output to sized buffer
        snprintf(txString, sizeof(txString), "PDy: %.2f V, PDo: %.2f V, norm: %.2f\n", volts0, volts1, norm_val);
        pTxCharacteristic->setValue(txString); // Set the value for the TX characteristic
        pTxCharacteristic->notify();
    }
}

// Send PPG data on its own characteristic
void ble_send_ppg(bool finger, float bpm, uint32_t ir, uint32_t red) {
    if (deviceConnected) {
        char txString[64];
        if (finger)
            snprintf(txString, sizeof(txString), "HR: %.0f bpm, IR: %lu, Red: %lu\n", bpm, (unsigned long)ir, (unsigned long)red);
        else
            snprintf(txString, sizeof(txString), "No finger, IR: %lu\n", (unsigned long)ir);
        pPpgCharacteristic->setValue(txString);
        pPpgCharacteristic->notify();
    }
}

// Restart advertising after a disconnect. Call once per loop.
void ble_poll(void) {
    // If the device disconnected and was previously connected
    if (!deviceConnected && oldDeviceConnected) {
        delay(500);
        pServer->startAdvertising();
        // Serial.println("Start advertising");
        oldDeviceConnected = deviceConnected;
    }
    // If the device just connected
    if (deviceConnected && !oldDeviceConnected) {
        oldDeviceConnected = deviceConnected;
    }
}
