#include <stdint.h>
#include "soc/rmt_reg.h"
#include "soc/gpio_reg.h"
#include "soc/io_mux_reg.h"
#include "soc/dport_reg.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"

#define ADSB_PIN 18
#define RMT_RAM_BASE 0x3FF56800

#define RMT_ITEM(dur0, lvl0, dur1, lvl1) \
    (((dur1) << 16) | ((lvl1) << 31) | ((dur0) << 0) | ((lvl0) << 15))

void init_adsb_rmt() {
    DPORT_SET_PERI_REG_MASK(DPORT_PERIP_CLK_EN_REG, DPORT_RMT_CLK_EN);
    DPORT_CLEAR_PERI_REG_MASK(DPORT_PERIP_RST_EN_REG, DPORT_RMT_RST);

    REG_SET_FIELD(RMT_CH0CONF0_REG, RMT_DIV_CNT_CH0, 40);
    REG_SET_FIELD(RMT_CH0CONF0_REG, RMT_MEM_SIZE_CH0, 2);
    REG_SET_BIT(RMT_APB_CONF_REG, RMT_APB_FIFO_MASK);

    REG_WRITE(GPIO_FUNC0_OUT_SEL_CFG_REG + (ADSB_PIN * 4), 87);
    REG_SET_BIT(GPIO_ENABLE_W1TS_REG, (1 << ADSB_PIN));
    REG_WRITE(IO_MUX_GPIO18_REG, (2 << 12));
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

    volatile uint32_t* rmt_ram = (volatile uint32_t*) RMT_RAM_BASE;
    uint32_t idx = 0;

    rmt_ram[idx++] = RMT_ITEM(1, 1, 1, 0);
    rmt_ram[idx++] = RMT_ITEM(1, 1, 4, 0);
    rmt_ram[idx++] = RMT_ITEM(1, 1, 1, 0);
    rmt_ram[idx++] = RMT_ITEM(1, 1, 6, 0);

    for(int i = 0; i < 112; i++) {
        if(tx_bits[i] == 1) {
            rmt_ram[idx++] = RMT_ITEM(1, 1, 1, 0);
        } else {
            rmt_ram[idx++] = RMT_ITEM(1, 0, 1, 1);
        }
    }

    rmt_ram[idx] = RMT_ITEM(0, 0, 0, 0);

    REG_SET_BIT(RMT_CH0CONF1_REG, RMT_MEM_RD_RST_CH0);
    REG_CLR_BIT(RMT_CH0CONF1_REG, RMT_MEM_RD_RST_CH0);
    REG_SET_BIT(RMT_CH0CONF1_REG, RMT_TX_START_CH0);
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