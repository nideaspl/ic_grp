#include <Arduino.h>
#include <Wire.h>
#include "ssd1306.h"


Adafruit_SSD1306 display(SCREEN_WIDTH, SCREEN_HEIGHT, &Wire, -1);

void lcd_init(void) {
    if (!display.begin(SSD1306_SWITCHCAPVCC, OLED_ADDR)) {
        Serial.println("Failed to initialise LCD");
        // while (1); // Keep waiting
    }
    display.display();
    delay(5000);
    display.clearDisplay();
}

/*
    The screen is split in two: fluorescence on top, PPG at the bottom.
    Call lcd_begin_frame(), draw each section, then lcd_end_frame().
*/
#define SECTION_Y(section) ((section) == LCD_SECTION_FLUO ? 0 : 34)
#define LINE_SPACING 10

void lcd_begin_frame(void) {
    display.clearDisplay();
    display.setTextSize(1);
    display.setTextColor(SSD1306_WHITE);
    display.drawFastHLine(0, 30, SCREEN_WIDTH, SSD1306_WHITE);
}

void lcd_draw_fluorescence(float volts0, float volts1, float norm) {
    int y = SECTION_Y(LCD_SECTION_FLUO);
    display.setCursor(0, y);
    display.printf("Normalised: %.4f", norm);
    display.setCursor(0, y + LINE_SPACING);
    display.printf("PD orange: %.2f V", volts0);
    display.setCursor(0, y + 2 * LINE_SPACING);
    display.printf("PD yellow: %.2f V", volts1);
}

void lcd_draw_ppg(bool finger, float bpm, uint32_t ir, uint32_t red) {
    int y = SECTION_Y(LCD_SECTION_PPG);
    display.setCursor(0, y);
    if (!finger)        display.print("PPG: place finger");
    else if (bpm > 0)   display.printf("PPG HR: %.0f bpm", bpm);
    else                display.print("PPG HR: measuring..");
    display.setCursor(0, y + LINE_SPACING);
    display.printf("IR:  %lu", (unsigned long)ir);
    display.setCursor(0, y + 2 * LINE_SPACING);
    display.printf("Red: %lu", (unsigned long)red);
}

void lcd_draw_message(uint8_t section, const char *line1, const char *line2) {
    int y = SECTION_Y(section);
    display.setCursor(0, y);
    display.print(line1);
    if (line2) {
        display.setCursor(0, y + LINE_SPACING);
        display.print(line2);
    }
}

void lcd_end_frame(void) {
    display.display();
    vTaskDelay(20);
}
