library ieee;
use ieee.std_logic_1164.all;

entity adsb_preamble_detector is
    port (
        clk_i               : in  std_logic;
        rst_i               : in  std_logic;
        data_in             : in  std_logic; 
        preamble_detected_o : out std_logic
    );
end entity adsb_preamble_detector;

architecture rtl of adsb_preamble_detector is
    -- 135 Bit Schieberegister fuer 5 us bei 27 MHz
    signal sr : std_logic_vector(134 downto 0);
begin
    process(clk_i, rst_i)
    begin
        if rst_i= '1' then
            sr <= (others => '0');
            preamble_detected_o <= '0';
        elsif rising_edge(clk_i) then
            -- Signal direkt weiterschieben
            sr <= sr(133 downto 0) & data_in;

            -- Auswertung der Signal-Historie (sr(134) ist das aelteste Bit)
            if sr(128) = '1' and sr(101) = '1' and sr(34) = '1' and sr(7) = '1' and
               sr(115) = '0' and sr(68) = '0' and sr(20) = '0' then
                preamble_detected_o <= '1';
            else
                preamble_detected_o <= '0';
            end if;
        end if;
    end process;
end architecture rtl;