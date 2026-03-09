library ieee;
use ieee.std_logic_1164.all;

entity adsb_top is
    port (
        clk_i  : in  std_ulogic;
        rst_i  : in  std_ulogic;
        rx_in  : in  std_ulogic;
        tx_out : out std_ulogic;

        -- Diagnose LEDs (Active-Low)
        led_preamble_o : out std_ulogic;
        led_crc_err_o  : out std_ulogic;
        led_valid_o    : out std_ulogic
    );
end adsb_top;

architecture rtl of adsb_top is

    -- Interne Verbindungssignale
    signal s_rst_active_high   : std_ulogic;
    signal s_rx_sync           : std_ulogic;
    signal s_preamble_detected : std_ulogic;
    signal s_raw_data          : std_ulogic_vector(111 downto 0);
    signal s_raw_data_valid    : std_ulogic;
    signal s_clean_data        : std_ulogic_vector(111 downto 0);
    signal s_clean_data_valid  : std_ulogic;
    signal s_crc_error         : std_ulogic;
    signal s_tx_data           : std_ulogic_vector(7 downto 0);
    signal s_tx_start          : std_ulogic;
    signal s_tx_busy           : std_ulogic;

    -- Diagnose Toggle-Register (Startwert '1' = LED aus)
    signal s_led_preamble_reg  : std_ulogic := '1';
    signal s_led_crc_err_reg   : std_ulogic := '1';
    signal s_led_valid_reg     : std_ulogic := '1';

    signal s_heartbeat_cnt : integer range 0 to 27000000 := 0;

    -- Komponenten-Deklarationen
    component oversampler is
        port (
            clk_i     : in  std_ulogic;
            rst_i     : in  std_ulogic;
            rx_in     : in  std_ulogic;
            rx_sync_o : out std_ulogic
        );
    end component;

    component preamble_detector is
        port (
            clk_i               : in  std_ulogic;
            rst_i               : in  std_ulogic;
            data_in             : in  std_ulogic;
            preamble_detected_o : out std_ulogic
        );
    end component;

    component demodulator is
        generic (
            G_DATA_BITS    : integer := 112;
            G_CLKS_PER_BIT : integer := 27;
            G_SAMPLE1_TICK : integer := 6;
            G_SAMPLE2_TICK : integer := 20
        );
        port (
            clk_i               : in  std_ulogic;
            rst_i               : in  std_ulogic;
            data_in             : in  std_ulogic;
            preamble_detected_i : in  std_ulogic;
            data_o              : out std_ulogic_vector(G_DATA_BITS-1 downto 0);
            data_valid_o        : out std_ulogic
        );
    end component;

    component crc_checker is
        port (
            clk_i        : in  std_ulogic;
            rst_i        : in  std_ulogic;
            data_i       : in  std_ulogic_vector(111 downto 0);
            data_valid_i : in  std_ulogic;
            data_o       : out std_ulogic_vector(111 downto 0);
            data_valid_o : out std_ulogic;
            crc_error_o  : out std_ulogic
        );
    end component;

    component uart_serializer is
        port (
            clk_i        : in  std_ulogic;
            rst_i        : in  std_ulogic;
            data_i       : in  std_ulogic_vector(111 downto 0);
            data_valid_i : in  std_ulogic;
            tx_busy_i    : in  std_ulogic;
            tx_data_o    : out std_ulogic_vector(7 downto 0);
            tx_start_o   : out std_ulogic
        );
    end component;

    component uart_tx is
        generic (
            CLK_FREQ  : integer := 27000000;
            BAUD_RATE : integer := 2000000
        );
        port (
            clk_i      : in  std_ulogic;
            rst_i      : in  std_ulogic;
            tx_start_i : in  std_ulogic;
            tx_data_i  : in  std_ulogic_vector(7 downto 0);
            tx_o       : out std_ulogic;
            tx_busy_o  : out std_ulogic
        );
    end component;
begin

    s_rst_active_high <= not rst_i;

    process(clk_i)
    begin
        if rising_edge(clk_i) then
            if s_rst_active_high = '1' then
                s_led_preamble_reg <= '1';
                s_led_crc_err_reg  <= '1';
                s_led_valid_reg    <= '1';
                s_heartbeat_cnt    <= 0;
            else
                -- Heartbeat auf LED 3 (Blinkt 2x pro Sekunde)
                if s_heartbeat_cnt = 13500000 then
                    s_heartbeat_cnt <= 0;
                    s_led_valid_reg <= not s_led_valid_reg;
                else
                    s_heartbeat_cnt <= s_heartbeat_cnt + 1;
                end if;

                -- Präambel Toggle auf LED 1
                if s_preamble_detected = '1' then
                    s_led_preamble_reg <= not s_led_preamble_reg;
                end if;
                
                -- CRC Error Toggle auf LED 2
                if s_crc_error = '1' then
                    s_led_crc_err_reg <= not s_led_crc_err_reg;
                end if;
            end if;
        end if;
    end process;

    led_preamble_o <= s_led_preamble_reg;
    led_crc_err_o  <= s_led_crc_err_reg;
    led_valid_o    <= s_led_valid_reg;

    -- 1. Instanz: Synchronisierung des asynchronen RF-Signals
    inst_oversampler : oversampler
        port map (
            clk_i     => clk_i,
            rst_i     => s_rst_active_high,
            rx_in     => rx_in,
            rx_sync_o => s_rx_sync
        );

    -- 2. Instanz: Suche nach dem 8-us ADS-B Header
    inst_preamble_detector : preamble_detector
        port map (
            clk_i               => clk_i,
            rst_i               => s_rst_active_high,
            data_in             => s_rx_sync,
            preamble_detected_o => s_preamble_detected
        );

    -- 3. Instanz: Manchester-Dekodierung der 112-Bit Payload
    inst_demodulator : demodulator
        generic map (
            G_DATA_BITS    => 112,
            G_CLKS_PER_BIT => 27,
            G_SAMPLE1_TICK => 6,
            G_SAMPLE2_TICK => 20
        )
        port map (
            clk_i               => clk_i,
            rst_i               => s_rst_active_high,
            data_in             => s_rx_sync,
            preamble_detected_i => s_preamble_detected,
            data_o              => s_raw_data,
            data_valid_o        => s_raw_data_valid
        );

    -- 4. Instanz: Validierung der Prüfsumme
    inst_crc_checker : crc_checker
        port map (
            clk_i        => clk_i,
            rst_i        => s_rst_active_high,
            data_i       => s_raw_data,
            data_valid_i => s_raw_data_valid,
            data_o       => s_clean_data,
            data_valid_o => s_clean_data_valid,
            crc_error_o  => s_crc_error
        );

    -- 5. Instanz: Serialisierung der 112-Bit-Payload in 14 Bytes
    inst_uart_serializer : uart_serializer
        port map (
            clk_i        => clk_i,
            rst_i        => s_rst_active_high,
            data_i       => s_clean_data,
            data_valid_i => s_clean_data_valid,
            tx_busy_i    => s_tx_busy,
            tx_data_o    => s_tx_data,
            tx_start_o   => s_tx_start
        );

    -- 6. Instanz: UART-Sender zur Übertragung an den PC
    inst_uart_tx : uart_tx
        generic map (
            CLK_FREQ  => 27000000,
            BAUD_RATE => 2000000
        )
        port map (
            clk_i      => clk_i,
            rst_i      => s_rst_active_high,
            tx_start_i => s_tx_start,
            tx_data_i  => s_tx_data,
            tx_o       => tx_out,
            tx_busy_o  => s_tx_busy
        );

end rtl;