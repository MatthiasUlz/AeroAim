#include <stdint.h>
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "driver/rmt_tx.h"
#include "esp_log.h"

#define ADSB_PIN 33

static rmt_channel_handle_t tx_channel = NULL;
static rmt_encoder_handle_t copy_encoder = NULL;

void init_adsb_rmt() {
    rmt_tx_channel_config_t tx_chan_config = {
        .clk_src = RMT_CLK_SRC_DEFAULT,
        .gpio_num = ADSB_PIN,
        .mem_block_symbols = 128, // Erhöht auf 128, um den ganzen Frame (117 Symb) zu speichern
        .resolution_hz = 2000000, 
        .trans_queue_depth = 4,
    };
    ESP_ERROR_CHECK(rmt_new_tx_channel(&tx_chan_config, &tx_channel));

    rmt_copy_encoder_config_t copy_encoder_config = {};
    ESP_ERROR_CHECK(rmt_new_copy_encoder(&copy_encoder_config, &copy_encoder));

    ESP_ERROR_CHECK(rmt_enable(tx_channel));
}

void send_adsb_frame(uint8_t payload[11]) {
    uint8_t tx_bits[112] = {0};
    uint8_t temp_bits[112] = {0};
    
    for(int i = 0; i < 11; i++) {
        for(int b = 0; b < 8; b++) {
            tx_bits[i * 8 + b] = (payload[i] >> (7 - b)) & 1;
            temp_bits[i * 8 + b] = tx_bits[i * 8 + b];
        }
    }

    uint8_t gen_bits[25] = {1,1,1,1,1,1,1,1,1,1,1,1,1,0,1,0,0,0,0,0,0,1,0,0,1};
    for(int i = 0; i < 88; i++) {
        if(temp_bits[i] == 1) {
            for(int j = 0; j < 25; j++) {
                temp_bits[i + j] ^= gen_bits[j];
            }
        }
    }
    
    for(int i = 88; i < 112; i++) {
        tx_bits[i] = temp_bits[i];
    }

    rmt_symbol_word_t symbols[120];
    int idx = 0;

    // Preamble
    symbols[idx++] = (rmt_symbol_word_t){{{1, 1, 1, 0}}};
    symbols[idx++] = (rmt_symbol_word_t){{{1, 1, 4, 0}}};
    symbols[idx++] = (rmt_symbol_word_t){{{1, 1, 1, 0}}};
    symbols[idx++] = (rmt_symbol_word_t){{{1, 1, 6, 0}}};

    // Payload (Manchester/PPM: 1 = H-L, 0 = L-H)
    for(int i = 0; i < 112; i++) {
        if(tx_bits[i] == 1) {
            symbols[idx++] = (rmt_symbol_word_t){{{1, 1, 1, 0}}};
        } else {
            symbols[idx++] = (rmt_symbol_word_t){{{1, 0, 1, 1}}};
        }
    }

    // Stop-Signal (LOW)
    symbols[idx++] = (rmt_symbol_word_t){{{0, 0, 0, 0}}};

    rmt_transmit_config_t tx_config = { .loop_count = 0 };

    // FIX: Übertragung der exakten Anzahl an Bytes
    ESP_ERROR_CHECK(rmt_transmit(tx_channel, copy_encoder, symbols, idx * sizeof(rmt_symbol_word_t), &tx_config));
    rmt_tx_wait_all_done(tx_channel, -1);
}

int app_main() {
    uint8_t payload[11] = {0x8D, 0x48, 0x40, 0xD6, 0x20, 0x2C, 0xC3, 0x71, 0xC3, 0x2C, 0xE0};
    
    init_adsb_rmt();
    
    while(1) {
        send_adsb_frame(payload);
        vTaskDelay(500 / portTICK_PERIOD_MS);
    }
    
    return 0;
}