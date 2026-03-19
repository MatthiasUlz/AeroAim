#include <stdint.h>
#include <string.h>
#include <math.h>
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "driver/rmt_tx.h"

#define ADS_B_PIN 33
#define RMT_TICK_HZ 2000000 // 2 MHz Taktung -> 1 Tick = 0.5 µs
#define ADSB_CRC_POLY 0xFFF409

typedef struct {
    float lat;
    float lon;
    int alt;
    uint32_t icao;
} aircraft_t;

aircraft_t my_plane = {47.00, 15.44, 30000, 0x440123}; // Start südlich von Graz
uint8_t adsb_msg[14];

void write_bits(uint8_t *buf, uint32_t val, int bit_pos, int len) {
    for (int i = 0; i < len; i++) {
        if ((val >> (len - 1 - i)) & 1)
            buf[(bit_pos + i) / 8] |= (1 << (7 - ((bit_pos + i) % 8)));
        else
            buf[(bit_pos + i) / 8] &= ~(1 << (7 - ((bit_pos + i) % 8)));
    }
}

uint8_t char_to_adsb(char c) {
    if (c >= 'A' && c <= 'Z') return c - 'A' + 1;
    if (c >= '0' && c <= '9') return c - '0' + 48;
    return 32; // Leerzeichen als Fallback
}

// Generiert die Identifikations-Nachricht (Typecode 4)
void encode_adsb_ident(uint8_t *msg, uint32_t icao, const char *callsign) {
    memset(msg, 0, 14);
    write_bits(msg, 17, 0, 5);      // DF 17
    write_bits(msg, 5, 5, 3);       // Capability (5 = Airborne)
    write_bits(msg, icao, 8, 24);   // ICAO
    write_bits(msg, 4, 32, 5);      // Typecode 4
    write_bits(msg, 1, 37, 3);      // Category (0 = No Category)

    for (int i = 0; i < 8; i++) {
        char c = (i < strlen(callsign)) ? callsign[i] : ' ';
        write_bits(msg, char_to_adsb(c), 40 + (i * 6), 6);
    }
}

// Generiert die Geschwindigkeits-Nachricht (Typecode 19, Subtype 1)
void encode_adsb_velocity(uint8_t *msg, uint32_t icao, int speed_knots, float heading_deg) {
    memset(msg, 0, 14);
    write_bits(msg, 17, 0, 5);      // DF 17
    write_bits(msg, 5, 5, 3);       // Capability
    write_bits(msg, icao, 8, 24);   // ICAO
    
    write_bits(msg, 19, 32, 5);     // Typecode 19
    write_bits(msg, 1, 37, 3);      // Subtype 1 (Normal velocity)
    write_bits(msg, 0, 40, 5);      // Intent, IFR, NACv (0 = no info)

    // Kurs in Bogenmass und Vektoren aufteilen
    float rad = heading_deg * M_PI / 180.0;
    float v_ew = speed_knots * sin(rad);
    float v_ns = speed_knots * cos(rad);

    // Vorzeichen (1 = West / Sued)
    int dir_ew = (v_ew < 0) ? 1 : 0;
    int dir_ns = (v_ns < 0) ? 1 : 0;

    // Werte (Geschwindigkeit + 1, 0 = Keine Information)
    int val_ew = (int)fabs(v_ew) + 1;
    if (val_ew > 1023) val_ew = 1023; // Max 10 Bit
    
    int val_ns = (int)fabs(v_ns) + 1;
    if (val_ns > 1023) val_ns = 1023;

    write_bits(msg, dir_ew, 45, 1);
    write_bits(msg, val_ew, 46, 10);
    write_bits(msg, dir_ns, 56, 1);
    write_bits(msg, val_ns, 57, 10);
    
    // Vertikale Rate und Differenz auf 0 belassen
    write_bits(msg, 0, 67, 21);
}

void encode_adsb_pos(uint8_t *msg, uint32_t icao, float lat, float lon, int alt, int odd) {
    memset(msg, 0, 14);
    write_bits(msg, 17, 0, 5);          // DF 17
    write_bits(msg, 5, 5, 3);           // Capability (5 = Airborne)
    write_bits(msg, icao, 8, 24);       // ICAO
    write_bits(msg, 11, 32, 5);         // Typecode 11
    
    uint32_t alt_enc = (alt + 1000) / 25;
    write_bits(msg, alt_enc, 40, 12);   
    
    write_bits(msg, 0, 52, 1);          
    write_bits(msg, odd, 53, 1);        
    
    // CPR Mapping
    float d_lat = odd ? (360.0f / 59.0f) : (360.0f / 60.0f);
    uint32_t lat_cpr = (uint32_t)((fmodf(lat, d_lat) / d_lat) * 131072);
    uint32_t lon_cpr = (uint32_t)((fmodf(lon, d_lat) / d_lat) * 131072); // Vereinfacht
    
    write_bits(msg, lat_cpr, 54, 17);
    write_bits(msg, lon_cpr, 71, 17);
}


void update_flight_physics(aircraft_t *ac) {
    ac->lat += 0.001; // Flug nach Norden
    ac->lon += 0.0002;
    if (ac->lat > 47.8) ac->lat = 46.8; // Reset wenn am Ennstal vorbei
}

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
        .mem_block_symbols = 128,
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
    rmt_symbol_word_t symbols[117];
    
    // 1. Präambel definieren (Längen in 0.5 µs Ticks)
    set_symbol(&symbols[0], 1, 1, 1, 0); // 0.5 µs High, 0.5 µs Low
    set_symbol(&symbols[1], 1, 1, 4, 0); // 0.5 µs High, 2 µs Low
    set_symbol(&symbols[2], 1, 1, 1, 0); // 0.5 µs High, 0.5 µs Low
    set_symbol(&symbols[3], 1, 1, 6, 0); // 0.5 µs High, 3 µs Low

    // Stop-Marker am Ende initialisieren
    set_symbol(&symbols[116], 0, 0, 0, 0);

    rmt_transmit_config_t tx_config = {
        .loop_count = 0, // Keine Hardware-Schleife, Steuerung über FreeRTOS
    };

    int frame_count = 0;

    while (1) {
        my_plane.lat += 0.0005; // Langsamere Bewegung für flüssige Karte
        my_plane.lon += 0.0001;
        if (my_plane.lat > 47.5) my_plane.lat = 47.0;

        if (frame_count % 5 == 0) {
            encode_adsb_ident(adsb_msg, my_plane.icao, "AEROAIM1");
        } else if (frame_count % 5 == 1) {
            encode_adsb_velocity(adsb_msg, my_plane.icao, 400, 11.3);
        } else {
            int is_odd = frame_count % 2;
            encode_adsb_pos(adsb_msg, my_plane.icao, my_plane.lat, my_plane.lon, my_plane.alt, is_odd);
        }
        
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
        
        frame_count++;
        vTaskDelay(pdMS_TO_TICKS(500));
    }
}