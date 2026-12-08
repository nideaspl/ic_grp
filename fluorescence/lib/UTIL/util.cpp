#include "util.h"


float get_channel_signal(float values[]) {
    float on_avg = calculate_average(values, (int)SAMPLES_PER_ON_CYCLE * WINDOW_RANGE_LEFT,
        (int)SAMPLES_PER_ON_CYCLE * WINDOW_RANGE_RIGHT);
    float off_avg = calculate_average(values, SAMPLES_PER_ON_CYCLE + (int)SAMPLES_PER_OFF_CYCLE * WINDOW_RANGE_LEFT,
        SAMPLES_PER_ON_CYCLE + (int)SAMPLES_PER_OFF_CYCLE * WINDOW_RANGE_RIGHT);
    return on_avg - off_avg;
}

float get_norm(float values0[], float values1[]) {
    // CHANNEL 0 / CHANNEL 1
    return get_channel_signal(values0) / get_channel_signal(values1);
}


float calculate_average(float *array, int left, int right) {
    float sum = 0;
    for (int i = left; i < right; i++) {
        sum += array[i];
    }
    return sum / (right - left);
}