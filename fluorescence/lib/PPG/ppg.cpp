#include "ppg.h"
#include "max30101.h"

#include <heartRate.h>  // SparkFun MAX3010x library: Maxim PBA beat detector
#include <uart.h>

#define PPG_TASK_CORE       0       // main loop() runs on core 1
#define PPG_TASK_PRIORITY   2
#define PPG_TASK_STACK      6144
#define PPG_POLL_MS         20      // ~2 samples per poll at 100 Hz; FIFO holds 320 ms
#define PPG_RETRY_MS        1000    // how often to look for a missing sensor
#define PPG_BPM_AVERAGE     4       // beats in the rolling average

static Max30101 sensor;
static TwoWire *ppgBus = nullptr;
static uint8_t ledAmp = 0x1F;
static bool streamToSerial = true;
static unsigned long startMillis = 0;

static PpgReading latest = {};
static portMUX_TYPE latestLock = portMUX_INITIALIZER_UNLOCKED;


static void publish(const PpgReading &r) {
    portENTER_CRITICAL(&latestLock);
    latest = r;
    portEXIT_CRITICAL(&latestLock);
}


void ppg_get_latest(PpgReading &out) {
    portENTER_CRITICAL(&latestLock);
    out = latest;
    portEXIT_CRITICAL(&latestLock);
}


static bool connect_sensor(void) {
    if (!sensor.begin(*ppgBus, ledAmp)) return false;
    Serial.printf("# PPG: MAX30101 online, %.0f Hz\n", sensor.sampleRateHz());
    return true;
}


static void ppg_task(void *arg) {
    static Max30101Sample buf[MAX30101_FIFO_DEPTH];

    PpgReading state = {};
    state.online = (bool)(uintptr_t)arg;   // result of the first probe in ppg_begin()

    // Timestamps follow the sensor's own sample clock, re-anchored to millis()
    // whenever the sensor (re)connects. t = 0 is when ppg_begin() was called.
    double anchorSec = 0.0;
    uint32_t sinceAnchor = 0;

    // Beat detection state
    bool haveLastBeat = false;
    uint32_t lastBeatIdx = 0;
    float beatRates[PPG_BPM_AVERAGE] = {0};
    uint8_t rateSpot = 0, rateCount = 0;

    TickType_t wake = xTaskGetTickCount();

    for (;;) {
        if (!state.online) {
            if (connect_sensor()) {
                state.online = true;
                anchorSec = (millis() - startMillis) / 1000.0;
                sinceAnchor = 0;
                haveLastBeat = false;
                rateCount = 0;
                publish(state);
            } else {
                vTaskDelay(pdMS_TO_TICKS(PPG_RETRY_MS));
            }
            wake = xTaskGetTickCount();
            continue;
        }

        uint8_t lost = 0;
        int n = sensor.readFifo(buf, MAX30101_FIFO_DEPTH, &lost);

        if (n < 0) {
            Serial.println("# PPG: sensor not responding, retrying");
            state.online = false;
            state.finger = false;
            state.bpm = 0;
            publish(state);
            continue;
        }

        if (n > 0) {
            const float rate = sensor.sampleRateHz();

            if (lost) {
                Serial.printf("# PPG: %u samples lost (FIFO overflow)\n", lost);
                state.lost += lost;
                sinceAnchor += lost;    // keep later timestamps on the sensor clock
            }

            for (int i = 0; i < n; i++) {
                const Max30101Sample &s = buf[i];
                bool finger = s.ir >= PPG_FINGER_THRESHOLD;
                bool beat = checkForBeat((int32_t)s.ir);

                if (!finger) {
                    haveLastBeat = false;
                    rateCount = 0;
                    state.bpm = 0;
                } else if (beat) {
                    if (haveLastBeat) {
                        float bpm = 60.0f * rate / (float)(sinceAnchor - lastBeatIdx);
                        if (bpm > 20.0f && bpm < 255.0f) {
                            beatRates[rateSpot] = bpm;
                            rateSpot = (rateSpot + 1) % PPG_BPM_AVERAGE;
                            if (rateCount < PPG_BPM_AVERAGE) rateCount++;

                            float sum = 0;
                            for (uint8_t k = 0; k < rateCount; k++) sum += beatRates[k];
                            state.bpm = sum / rateCount;
                        }
                    }
                    haveLastBeat = true;
                    lastBeatIdx = sinceAnchor;
                }

                if (streamToSerial) {
                    double t = anchorSec + sinceAnchor / (double)rate;
                    serial_ppg_record(t, s.red, s.ir, s.green, state.bpm);
                }

                sinceAnchor++;
                state.samples++;
                state.finger = finger;
                state.red = s.red;
                state.ir = s.ir;
                state.green = s.green;
            }
            publish(state);
        }

        vTaskDelayUntil(&wake, pdMS_TO_TICKS(PPG_POLL_MS));
    }
}


bool ppg_begin(TwoWire &bus, uint8_t ledAmplitude, bool streamSerial) {
    ppgBus = &bus;
    ledAmp = ledAmplitude;
    streamToSerial = streamSerial;
    startMillis = millis();

    bool found = connect_sensor();
    if (!found) {
        Serial.println("# PPG: MAX30101 not found, will keep retrying");
    }

    xTaskCreatePinnedToCore(ppg_task, "ppg", PPG_TASK_STACK, (void *)(uintptr_t)found,
                            PPG_TASK_PRIORITY, NULL, PPG_TASK_CORE);
    return found;
}
