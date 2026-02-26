library ieee;
use ieee.std_logic_1164.all;

entity adsb_top is
    port (
        clk_i  : in  std_ulogic;
        rst_i  : in  std_ulogic;
        rx_in  : in  std_ulogic;
        tx_out : out std_ulogic
    );
end adsb_top;

architecture rtl of adsb_top is

    -- Interne Verbindungssignale
    signal s_rx_sync           : std_ulogic;
    signal s_preamble_detected : std_ulogic;
    signal s_raw_data          : std_ulogic_vector(111 downto 0);
    signal s_raw_data_valid    : std_ulogic;
    signal s_clean_data        : std_ulogic_vector(111 downto 0);
    signal s_clean_data_valid  : std_ulogic;
    signal s_crc_error         : std_ulogic;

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

begin

    -- 1. Instanz: Synchronisierung des asynchronen RF-Signals
    inst_oversampler : oversampler
        port map (
            clk_i     => clk_i,
            rst_i     => rst_i,
            rx_in     => rx_in,
            rx_sync_o => s_rx_sync
        );

    -- 2. Instanz: Suche nach dem 8-us ADS-B Header
    inst_preamble_detector : preamble_detector
        port map (
            clk_i               => clk_i,
            rst_i               => rst_i,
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
            rst_i               => rst_i,
            data_in             => s_rx_sync,
            preamble_detected_i => s_preamble_detected,
            data_o              => s_raw_data,
            data_valid_o        => s_raw_data_valid
        );

    -- 4. Instanz: Validierung der Prüfsumme
    inst_crc_checker : crc_checker
        port map (
            clk_i        => clk_i,
            rst_i        => rst_i,
            data_i       => s_raw_data,
            data_valid_i => s_raw_data_valid,
            data_o       => s_clean_data,
            data_valid_o => s_clean_data_valid,
            crc_error_o  => s_crc_error
        );

    -- Default-Zustand für UART TX bis zur Implementierung des Senders
    tx_out <= '1';

end rtl;