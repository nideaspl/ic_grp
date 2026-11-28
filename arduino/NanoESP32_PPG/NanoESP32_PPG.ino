#include "ble.h"
#include "fluorescence_data.h"

#include <math.h>

namespace {
constexpr uint32_t kSampleIntervalMs = 3000;
size_t sampleIndex = 0;
uint32_t lastSampleMs = 0;
bool wasConnected = false;
}

void setup() {
  Serial.begin(115200);
  ble_init();
  Serial.println(
      "Fluorescence dataset playback ready: 180 samples at 3-second intervals.");
  Serial.println("PD0/PD1 voltages are unavailable in this dataset.");
}

void loop() {
  const uint32_t nowMs = millis();
  if (!ble_is_connected()) {
    wasConnected = false;
    delay(1);
    return;
  }

  if (!wasConnected) {
    lastSampleMs = nowMs - kSampleIntervalMs;
    wasConnected = true;
  }

  if (sampleIndex >= kFluorescenceSampleCount ||
      nowMs - lastSampleMs < kSampleIntervalMs) {
    delay(1);
    return;
  }

  lastSampleMs = nowMs;
  const FluorescenceSample& sample = kFluorescenceSamples[sampleIndex];
  ble_send(sample.elapsedSeconds, NAN, NAN, sample.intensity);
  Serial.printf("FLUORESCENCE,%u,%.5f,%.5f\n",
                static_cast<unsigned>(sampleIndex + 1), sample.elapsedSeconds,
                sample.intensity);
  ++sampleIndex;
}
