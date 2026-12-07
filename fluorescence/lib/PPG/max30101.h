#ifndef __MAX30101_H
#define __MAX30101_H

#include <Arduino.h>
#include <Wire.h>

#define MAX30101_I2C_ADDR   0x57
#define MAX30101_PART_ID    0x15    // Same part ID as MAX30102 / MAX30105
#define MAX30101_FIFO_DEPTH 32

struct Max30101Sample {
    uint32_t red;
    uint32_t ir;
    uint32_t green;
};

/*
    Minimal register-level driver for the MAX30101.

    Configured in multi-LED mode (red, IR, green), 400 sps with 4-sample averaging
    (100 Hz output), 411 us pulse width (18-bit), 4096 nA ADC range.

    readFifo() drains the whole 32-sample on-chip FIFO in one go, so no samples are
    lost as long as it is called at least every ~300 ms.
*/
class Max30101 {
public:
    // Probe, reset and configure. Returns false if no MAX3010x answers on `bus`.
    bool begin(TwoWire &bus, uint8_t ledAmplitude);

    // Copy up to `maxSamples` waiting samples into `out` (oldest first).
    // Returns the number of samples read, or -1 on an I2C error.
    // `lost` receives the number of samples the sensor discarded due to FIFO overflow.
    int readFifo(Max30101Sample *out, int maxSamples, uint8_t *lost);

    // Output sample rate actually programmed into the sensor (after averaging).
    float sampleRateHz() const { return _rateHz; }

private:
    bool writeReg(uint8_t reg, uint8_t value);
    bool readRegs(uint8_t reg, uint8_t *buf, size_t len);

    TwoWire *_bus = nullptr;
    float _rateHz = 0.0f;
};

#endif
