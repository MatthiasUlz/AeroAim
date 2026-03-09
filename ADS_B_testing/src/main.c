#include <stdint.h>
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "driver/rmt_tx.h"

#define ADS_B_PIN 33
#define RMT_TICK_HZ 2000000 // 2 MHz Taktung -> 1 Tick = 0.5 µs
#define ADSB_CRC_POLY 0xFFFA0480

// Beispiel-Nachricht: 112-Bit Extended Squitter (Airborne Position)
uint8_t adsb_msg[14] = {
    0x8D, 0x48, 0x40, 0xD6, 0x20, 0x2C, 0xC3, 0x71, 0xC3, 0x2C, 0xE0, 0x00, 0x00, 0x00
};

// 24-Bit CRC Berechnung für ADS-B
void calculate_crc(uint8_t *msg) {
    uint32_t crc = 0;
    
    // 11 Bytes Daten verarbeiten
    for (int i = 0; i < 11; i++) {
        for (int bit = 7; bit >= 0; bit--) {
            uint8_t data_bit = (msg[i] >> bit) & 1;
            uint8_t crc_msb = (crc >> 23) & 1;
            crc = (crc << 1) & 0xFFFFFF;
            if (data_bit ^ crc_msb) {
                crc ^= ADSB_CRC_POLY;
            }
        }
    }
    
    // 24 Null-Bits für die Verschiebung
    for (int i = 0; i < 24; i++) {
        uint8_t crc_msb = (crc >> 23) & 1;
        crc = (crc << 1) & 0xFFFFFF;
        if (crc_msb) {
            crc ^= ADSB_CRC_POLY;
        }
    }
    
    // CRC anhängen
    msg[11] = (crc >> 16) & 0xFF;
    msg[12] = (crc >> 8) & 0xFF;
    msg[13] = crc & 0xFF;
}

// Hilfsfunktion zum Setzen eines RMT-Symbols via direktem 32-Bit Registerzugriff
void set_symbol(rmt_symbol_word_t *sym, uint16_t d1, uint8_t l1, uint16_t d2, uint8_t l2) {
    sym->val = (d1 & 0x7FFF) | ((l1 & 1) << 15) | ((d2 & 0x7FFF) << 16) | ((l2 & 1) << 31);
}

void app_main(void) {
    rmt_tx_channel_config_t tx_cfg = {
        .clk_src = RMT_CLK_SRC_DEFAULT,
        .gpio_num = ADS_B_PIN,
        .mem_block_symbols = 64, // Standard ESP32 RMT Blockgröße
        .resolution_hz = RMT_TICK_HZ,
        .trans_queue_depth = 4,
    };
    rmt_channel_handle_t tx_chan = NULL;
    rmt_new_tx_channel(&tx_cfg, &tx_chan);
    rmt_enable(tx_chan);

    rmt_encoder_handle_t copy_encoder = NULL;
    rmt_copy_encoder_config_t copy_enc_cfg = {};
    rmt_new_copy_encoder(&copy_enc_cfg, &copy_encoder);

    // 4 Symbole Präambel + 112 Symbole Daten = 116 Symbole
    rmt_symbol_word_t symbols[116];
    
    // 1. Präambel definieren (Längen in 0.5 µs Ticks)
    set_symbol(&symbols[0], 1, 1, 1, 0); // 0.5 µs High, 0.5 µs Low
    set_symbol(&symbols[1], 1, 1, 4, 0); // 0.5 µs High, 2 µs Low
    set_symbol(&symbols[2], 1, 1, 1, 0); // 0.5 µs High, 0.5 µs Low
    set_symbol(&symbols[3], 1, 1, 6, 0); // 0.5 µs High, 3 µs Low

    

    rmt_transmit_config_t tx_config = {
        .loop_count = 0, // Keine Hardware-Schleife, Steuerung über FreeRTOS
    };

    while (1) {
        calculate_crc(adsb_msg);

        // 2. Daten definieren (Manchester-Codierung)
        for (int i = 0; i < 112; i++) {
            uint8_t bit = (adsb_msg[i / 8] >> (7 - (i % 8))) & 1;
            if (bit) {
                set_symbol(&symbols[4 + i], 1, 1, 1, 0); // '1': 0.5 µs High -> 0.5 µs Low
            } else {
                set_symbol(&symbols[4 + i], 1, 0, 1, 1); // '0': 0.5 µs Low -> 0.5 µs High
            }
        }

        rmt_transmit(tx_chan, copy_encoder, symbols, sizeof(symbols), &tx_config);
        rmt_tx_wait_all_done(tx_chan, -1);
        vTaskDelay(pdMS_TO_TICKS(500));
    }
}