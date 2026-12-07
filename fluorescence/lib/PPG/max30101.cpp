#include "max30101.h"

// Register map
#define REG_FIFO_WR_PTR     0x04
#define REG_OVF_COUNTER     0x05
#define REG_FIFO_RD_PTR     0x06
#define REG_FIFO_DATA       0x07
#define REG_FIFO_CONFIG     0x08
#define REG_MODE_CONFIG     0x09
#define REG_SPO2_CONFIG     0x0A
#define REG_LED1_PA         0x0C    // red
#define REG_LED2_PA         0x0D    // IR
#define REG_LED3_PA         0x0E    // green
#define REG_MULTI_LED_1     0x11    // SLOT2[6:4] | SLOT1[2:0]
#define REG_MULTI_LED_2     0x12    // SLOT4[6:4] | SLOT3[2:0]
#define REG_PART_ID         0xFF

// Field values
#define MODE_RESET          0x40
#define MODE_MULTI_LED      0x07
#define FIFO_SMP_AVE_4      (0x02 << 5)
#define FIFO_ROLLOVER_EN    0x10
#define SPO2_ADC_RGE_4096   (0x01 << 5)
#define SPO2_SR_400         (0x03 << 2)
#define SPO2_LED_PW_411     0x03
#define SLOT_RED            0x01
#define SLOT_IR             0x02
#define SLOT_GREEN          0x03

#define SAMPLE_AVERAGING    4
#define ACTIVE_LEDS         3
#define BYTES_PER_SAMPLE    (ACTIVE_LEDS * 3)
// ESP32 Wire buffer is 128 bytes; 14 samples x 9 bytes = 126 bytes per transfer.
#define SAMPLES_PER_CHUNK   14

static const uint16_t SAMPLE_RATE_TABLE[8] = {50, 100, 200, 400, 800, 1000, 1600, 3200};


bool Max30101::begin(TwoWire &bus, uint8_t ledAmplitude) {
    _bus = &bus;

    uint8_t id = 0;
    if (!readRegs(REG_PART_ID, &id, 1) || id != MAX30101_PART_ID) {
        return false;
    }

    // Soft reset, then wait for the RESET bit to self-clear
    if (!writeReg(REG_MODE_CONFIG, MODE_RESET)) return false;
    uint8_t mode = MODE_RESET;
    unsigned long t0 = millis();
    while ((mode & MODE_RESET) && (millis() - t0 < 100)) {
        delay(1);
        if (!readRegs(REG_MODE_CONFIG, &mode, 1)) return false;
    }

    bool ok = true;
    ok &= writeReg(REG_FIFO_CONFIG, FIFO_SMP_AVE_4 | FIFO_ROLLOVER_EN);
    ok &= writeReg(REG_SPO2_CONFIG, SPO2_ADC_RGE_4096 | SPO2_SR_400 | SPO2_LED_PW_411);
    ok &= writeReg(REG_LED1_PA, ledAmplitude);
    ok &= writeReg(REG_LED2_PA, ledAmplitude);
    ok &= writeReg(REG_LED3_PA, ledAmplitude);
    ok &= writeReg(REG_MULTI_LED_1, (SLOT_IR << 4) | SLOT_RED);
    ok &= writeReg(REG_MULTI_LED_2, SLOT_GREEN);
    ok &= writeReg(REG_MODE_CONFIG, MODE_MULTI_LED);

    // Empty the FIFO so the first read starts fresh
    ok &= writeReg(REG_FIFO_WR_PTR, 0);
    ok &= writeReg(REG_OVF_COUNTER, 0);
    ok &= writeReg(REG_FIFO_RD_PTR, 0);
    if (!ok) return false;

    // Read the rate back: the sensor programs a lower rate if the requested one
    // is not achievable with the chosen pulse width.
    uint8_t spo2 = 0;
    if (!readRegs(REG_SPO2_CONFIG, &spo2, 1)) return false;
    _rateHz = SAMPLE_RATE_TABLE[(spo2 >> 2) & 0x07] / (float)SAMPLE_AVERAGING;

    return true;
}


int Max30101::readFifo(Max30101Sample *out, int maxSamples, uint8_t *lost) {
    // FIFO_WR_PTR, OVF_COUNTER, FIFO_RD_PTR are consecutive registers
    uint8_t ptr[3];
    if (!readRegs(REG_FIFO_WR_PTR, ptr, sizeof(ptr))) return -1;

    uint8_t wr = ptr[0] & 0x1F;
    uint8_t ovf = ptr[1] & 0x1F;
    uint8_t rd = ptr[2] & 0x1F;

    int pending = (wr - rd) & 0x1F;
    if (pending == 0 && ovf > 0) pending = MAX30101_FIFO_DEPTH;   // FIFO completely full
    if (pending > maxSamples) pending = maxSamples;
    if (lost) *lost = ovf;

    int done = 0;
    while (done < pending) {
        int n = min(pending - done, SAMPLES_PER_CHUNK);
        uint8_t raw[SAMPLES_PER_CHUNK * BYTES_PER_SAMPLE];
        if (!readRegs(REG_FIFO_DATA, raw, n * BYTES_PER_SAMPLE)) return -1;

        for (int i = 0; i < n; i++) {
            const uint8_t *p = &raw[i * BYTES_PER_SAMPLE];
            // Each channel is 3 bytes, MSB first, 18 significant bits
            out[done + i].red   = (((uint32_t)p[0] << 16) | ((uint32_t)p[1] << 8) | p[2]) & 0x3FFFF;
            out[done + i].ir    = (((uint32_t)p[3] << 16) | ((uint32_t)p[4] << 8) | p[5]) & 0x3FFFF;
            out[done + i].green = (((uint32_t)p[6] << 16) | ((uint32_t)p[7] << 8) | p[8]) & 0x3FFFF;
        }
        done += n;
    }
    return done;
}


bool Max30101::writeReg(uint8_t reg, uint8_t value) {
    _bus->beginTransmission(MAX30101_I2C_ADDR);
    _bus->write(reg);
    _bus->write(value);
    return _bus->endTransmission() == 0;
}


bool Max30101::readRegs(uint8_t reg, uint8_t *buf, size_t len) {
    _bus->beginTransmission(MAX30101_I2C_ADDR);
    _bus->write(reg);
    if (_bus->endTransmission(false) != 0) return false;   // repeated start

    if (_bus->requestFrom((uint16_t)MAX30101_I2C_ADDR, len, true) != len) return false;
    for (size_t i = 0; i < len; i++) {
        buf[i] = _bus->read();
    }
    return true;
}
