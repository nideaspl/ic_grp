#ifndef __APP_CONFIG_H
#define __APP_CONFIG_H

/*
    Application configuration.

    The toggles and pins below are normally set from build_flags in platformio.ini.
    The values here are only fallbacks used when a flag is not given there.

    Board: Arduino Nano ESP32. Pins use the Nano's printed names (D2, A4, ...);
    the core translates them to ESP32-S3 GPIO numbers.
*/

// ---------------------------------------------------------------------------
// Subsystem toggles (1 = on, 0 = off)
// ---------------------------------------------------------------------------
#ifndef ENABLE_FLUORESCENCE
#define ENABLE_FLUORESCENCE 1   // ADS1115 photodiode readout + excitation LED PWM
#endif

#ifndef ENABLE_PPG
#define ENABLE_PPG 1            // MAX30101 PPG sensor
#endif

// ---------------------------------------------------------------------------
// I2C bus 0 (Wire): fluorescence ADS1115 + SSD1306 OLED
// Nano default I2C pins: A4 = SDA, A5 = SCL (wired this way on the main board)
// ---------------------------------------------------------------------------
#ifndef FLUO_I2C_SDA
#define FLUO_I2C_SDA SDA
#endif

#ifndef FLUO_I2C_SCL
#define FLUO_I2C_SCL SCL
#endif

// ---------------------------------------------------------------------------
// I2C bus 1 (Wire1): MAX30101 PPG only
// Kept on its own ESP32 I2C controller and pins so it never shares wires,
// pull-ups or bus timing with the fluorescence board.
// ---------------------------------------------------------------------------
// D2/D3 are unused by the main board (it only uses A0, A4, A5).
#ifndef PPG_I2C_SDA
#define PPG_I2C_SDA D2
#endif

#ifndef PPG_I2C_SCL
#define PPG_I2C_SCL D3
#endif

#ifndef PPG_I2C_FREQ
#define PPG_I2C_FREQ 400000     // MAX30101 supports 400 kHz fast mode
#endif

#ifndef PPG_LED_AMPLITUDE
#define PPG_LED_AMPLITUDE 0x1F  // LED drive current, 0.2 mA per LSB (0x1F = 6.2 mA)
#endif

#ifndef PPG_SERIAL_STREAM
#define PPG_SERIAL_STREAM 1     // 1 = print every raw PPG sample as a "PPG ..." serial line
#endif

#endif
