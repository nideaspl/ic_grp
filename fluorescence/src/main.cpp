#include <Arduino.h>
#include <Wire.h>

#include "app_config.h"

#include <ads1115.h>
#include <ssd1306.h>
#include <led.h>
#include <ble.h>
#include <uart.h>
#include <util.h>
#include <ppg.h>

/*
    Two independent measurement paths, each switched on/off in platformio.ini:

    Fluorescence (ENABLE_FLUORESCENCE)
        ADS1115 + OLED on I2C bus 0 (Wire), LED PWM, sampled here in loop() every 200 ms.
        Serial: untagged "<t> <pd0> <pd1> <norm>" lines (format unchanged; pd0/pd1 = ADS1115 AIN0/AIN1).
        BLE:    CHARACTERISTIC_UUID_TX, read by the Field Notes app. One packet per completed
                LED on/off cycle (100 samples x 200 ms = 20 s), when a fresh norm value exists.

    PPG (ENABLE_PPG)
        MAX30101 alone on I2C bus 1 (Wire1), read by its own FreeRTOS task on core 0 at 100 Hz.
        Serial: "PPG <t> <red> <ir> <green> <bpm>" lines.
        BLE:    CHARACTERISTIC_UUID_PPG_TX.
*/

// Sample period
#define SAMPLING_TIME_MS 200

// Serial configuration
#define BAUD_RATE 115200
#define SERIAL_TX_BUFFER 2048   // lets the PPG task queue lines without blocking

// ADC readings configuration
float pd_0[SAMPLES_PER_ON_CYCLE+SAMPLES_PER_OFF_CYCLE];
float pd_1[SAMPLES_PER_ON_CYCLE+SAMPLES_PER_OFF_CYCLE];

// PWM settings
float pwm_duty_cycle = 0.85;

// Counter initialisation
int sampleCounter = 1;
int totalSampleCounter = 1;
int cycleCounter = 1;

float norm_val = 0.0;
float volts0 = 0.0;
float volts1 = 0.0;

// Per-cycle results for BLE: set when a cycle completes, cleared once sent
float pd0_signal = 0.0;
float pd1_signal = 0.0;
bool cycle_result_ready = false;

// True only if the fluorescence path is enabled AND the ADS1115 answered at boot
bool fluorescence_active = false;


// One 200 ms step of the fluorescence measurement (unchanged logic)
static void fluorescence_step(void) {
    int cycle_finish_flag = led_control(pwm_duty_cycle, sampleCounter);

    int data_index = sampleCounter - 1;
    adc_read_store(pd_0, pd_1, data_index);
    volts0 = pd_0[data_index];
    volts1 = pd_1[data_index];

    if (sampleCounter == SAMPLES_PER_ON_CYCLE + SAMPLES_PER_OFF_CYCLE) {
        norm_val = get_norm(pd_0, pd_1);
        pd0_signal = get_channel_signal(pd_0);
        pd1_signal = get_channel_signal(pd_1);
        cycle_result_ready = true;
    }

    serial_update_record(volts0, volts1, norm_val, sampleCounter, totalSampleCounter, cycleCounter);

    sampleCounter++;
    totalSampleCounter++;

    if (cycle_finish_flag) {
        sampleCounter = 1; // ++
        cycleCounter++;

        memset(pd_0, 0, sizeof(pd_0));
        memset(pd_1, 0, sizeof(pd_1));
    }
}


void setup() {
#if !ARDUINO_USB_CDC_ON_BOOT
    // Hardware UART only; on the Nano ESP32 Serial is native USB and needs no extra buffer
    Serial.setTxBufferSize(SERIAL_TX_BUFFER);
#endif
    Serial.begin(BAUD_RATE);

    // I2C bus 0: fluorescence board + OLED
    Wire.begin(FLUO_I2C_SDA, FLUO_I2C_SCL);
    lcd_init();

    if (ENABLE_FLUORESCENCE) {
        fluorescence_active = adc_init();
        if (fluorescence_active) {
            led_pwm_init(pwm_duty_cycle);
        } else {
            Serial.println("# FLUO: ADS1115 not found on I2C bus 0, fluorescence disabled");
        }
    } else {
        Serial.println("# FLUO: disabled (ENABLE_FLUORESCENCE=0)");
    }

    ble_init();

    // I2C bus 1: PPG only. Started last so its timestamps begin with loop().
    if (ENABLE_PPG) {
        Wire1.begin(PPG_I2C_SDA, PPG_I2C_SCL, PPG_I2C_FREQ);
        ppg_begin(Wire1, PPG_LED_AMPLITUDE, PPG_SERIAL_STREAM);
    } else {
        Serial.println("# PPG: disabled (ENABLE_PPG=0)");
    }
}


void loop() {
    unsigned long startMillis = millis();

    if (fluorescence_active) {
        fluorescence_step();
    }

    PpgReading ppg = {};
    if (ENABLE_PPG) {
        ppg_get_latest(ppg);
    }

    // OLED: fluorescence on top, PPG below
    lcd_begin_frame();
    if (fluorescence_active)        lcd_draw_fluorescence(volts0, volts1, norm_val);
    else if (ENABLE_FLUORESCENCE)   lcd_draw_message(LCD_SECTION_FLUO, "Fluorescence:", "ADS1115 not found");
    else                            lcd_draw_message(LCD_SECTION_FLUO, "Fluorescence: OFF", NULL);

    if (!ENABLE_PPG)                lcd_draw_message(LCD_SECTION_PPG, "PPG: OFF", NULL);
    else if (!ppg.online)           lcd_draw_message(LCD_SECTION_PPG, "PPG: not detected", "searching...");
    else                            lcd_draw_ppg(ppg.finger, ppg.bpm, ppg.ir, ppg.red);
    lcd_end_frame();

    // BLE: each sensor on its own characteristic.
    // Fluorescence goes out once per cycle: the app plots every packet as a new point.
    if (fluorescence_active && cycle_result_ready) {
        ble_send(pd0_signal, pd1_signal, norm_val);
        cycle_result_ready = false;
    }
    if (ENABLE_PPG && ppg.online)   ble_send_ppg(ppg.finger, ppg.bpm, ppg.ir, ppg.red);
    ble_poll();

    unsigned long endMillis = millis();
    unsigned long elapsedTime = endMillis - startMillis;
    // Period control
    if (elapsedTime < SAMPLING_TIME_MS) {
        vTaskDelay((SAMPLING_TIME_MS - elapsedTime) / portTICK_PERIOD_MS);
    }
}
