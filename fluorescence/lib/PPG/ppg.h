#ifndef __PPG_H
#define __PPG_H

#include <Arduino.h>
#include <Wire.h>

// Raw IR counts below this mean nothing is on the sensor
#define PPG_FINGER_THRESHOLD 50000

struct PpgReading {
    bool     online;    // sensor detected and being read
    bool     finger;    // IR level above PPG_FINGER_THRESHOLD
    uint32_t red;       // most recent raw 18-bit counts
    uint32_t ir;
    uint32_t green;
    float    bpm;       // rolling-average heart rate, 0 until a few beats are seen
    uint32_t samples;   // samples acquired since start
    uint32_t lost;      // samples dropped by the sensor (FIFO overflow)
};

/*
    Start PPG acquisition on its own I2C bus and FreeRTOS task.

    `bus` must already be started with Wire1.begin(sda, scl, freq).
    The task runs on core 0, independent of the 200 ms fluorescence loop on core 1.
    If the sensor is missing it keeps retrying once a second, so it can be plugged in later.

    Returns true if the sensor was found straight away.
*/
bool ppg_begin(TwoWire &bus, uint8_t ledAmplitude, bool streamSerial);

// Thread-safe snapshot of the latest values (for the LCD / BLE in the main loop)
void ppg_get_latest(PpgReading &out);

#endif
