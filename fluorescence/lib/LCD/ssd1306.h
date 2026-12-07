#ifndef __SSD1306_H
#define __SSD1306_H

#include <Adafruit_SSD1306.h>

#define SCREEN_WIDTH 128
#define SCREEN_HEIGHT 64
#define OLED_ADDR 0x3C


#define LCD_SECTION_FLUO 0  // top half
#define LCD_SECTION_PPG  1  // bottom half

void lcd_init(void);
void lcd_begin_frame(void);
void lcd_draw_fluorescence(float volts0, float volts1, float norm);
void lcd_draw_ppg(bool finger, float bpm, uint32_t ir, uint32_t red);
void lcd_draw_message(uint8_t section, const char *line1, const char *line2);
void lcd_end_frame(void);


#endif