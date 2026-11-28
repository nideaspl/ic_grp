#pragma once

#include <Arduino.h>
#include <BLE2902.h>
#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEUtils.h>

#include <cstring>

namespace ppg_ble {

static constexpr char kDeviceName[] = "NanoESP32";
static constexpr char kServiceUuid[] =
    "7d2a0001-9c31-4f41-9b7c-5f37d10a1000";
static constexpr char kMeasurementUuid[] =
    "7d2a0002-9c31-4f41-9b7c-5f37d10a1000";
static constexpr size_t kPacketSize = 20;

static BLECharacteristic* measurementCharacteristic = nullptr;
static BLEAdvertising* advertising = nullptr;
static volatile bool deviceConnected = false;
static volatile bool restartAdvertising = false;
static uint32_t sequenceNumber = 0;

class ServerCallbacks final : public BLEServerCallbacks {
 public:
  void onConnect(BLEServer*) override { deviceConnected = true; }

  void onDisconnect(BLEServer*) override {
    deviceConnected = false;
    restartAdvertising = true;
  }
};

}  // namespace ppg_ble

inline void ble_init() {
  BLEDevice::init(ppg_ble::kDeviceName);

  BLEServer* server = BLEDevice::createServer();
  server->setCallbacks(new ppg_ble::ServerCallbacks());

  BLEService* service = server->createService(ppg_ble::kServiceUuid);
  ppg_ble::measurementCharacteristic = service->createCharacteristic(
      ppg_ble::kMeasurementUuid,
      BLECharacteristic::PROPERTY_READ | BLECharacteristic::PROPERTY_NOTIFY);
  ppg_ble::measurementCharacteristic->addDescriptor(new BLE2902());

  uint8_t initialPacket[ppg_ble::kPacketSize] = {};
  ppg_ble::measurementCharacteristic->setValue(
      initialPacket, sizeof(initialPacket));
  service->start();

  ppg_ble::advertising = server->getAdvertising();
  ppg_ble::advertising->addServiceUUID(ppg_ble::kServiceUuid);
  ppg_ble::advertising->setScanResponse(true);
  ppg_ble::advertising->start();
}

inline void ble_poll() {
  if (ppg_ble::restartAdvertising && ppg_ble::advertising != nullptr) {
    ppg_ble::restartAdvertising = false;
    ppg_ble::advertising->start();
  }
}

inline bool ble_is_connected() {
  ble_poll();
  return ppg_ble::deviceConnected;
}

inline void ble_send(float sourceElapsedSeconds, float pd0Volts,
                     float pd1Volts, float normalizedIntensity) {
  ble_poll();
  if (!ppg_ble::deviceConnected ||
      ppg_ble::measurementCharacteristic == nullptr) {
    return;
  }

  uint8_t packet[ppg_ble::kPacketSize];
  const uint32_t sequence = ppg_ble::sequenceNumber++;
  memcpy(packet, &sequence, sizeof(sequence));
  memcpy(packet + 4, &sourceElapsedSeconds, sizeof(sourceElapsedSeconds));
  memcpy(packet + 8, &pd0Volts, sizeof(pd0Volts));
  memcpy(packet + 12, &pd1Volts, sizeof(pd1Volts));
  memcpy(packet + 16, &normalizedIntensity, sizeof(normalizedIntensity));

  ppg_ble::measurementCharacteristic->setValue(packet, sizeof(packet));
  ppg_ble::measurementCharacteristic->notify();
}

inline void ble_send(float pd0Volts, float pd1Volts,
                     float normalizedIntensity) {
  ble_send(NAN, pd0Volts, pd1Volts, normalizedIntensity);
}
