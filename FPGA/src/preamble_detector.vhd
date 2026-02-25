library ieee;
use ieee.std_logic_1164.all;

entity preamble_detector is
    port (
        clk_i               : in  std_ulogic;
        rst_i               : in  std_ulogic;
        data_in             : in  std_ulogic; 
        preamble_detected_o : out std_ulogic
    );
end entity preamble_detector;

architecture rtl of preamble_detector is
    -- 135 Bit Schieberegister fuer 8 us bei 27 MHz
    signal sr : std_ulogic_vector(215 downto 0);
begin
    process(clk_i, rst_i)
    begin
        if rst_i= '1' then
            sr <= (others => '0');
            preamble_detected_o <= '0';
        elsif rising_edge(clk_i) then
            -- Signal direkt weiterschieben
            sr <= sr(214 downto 0) & data_in;

            -- Auswertung der Signal-Historie (sr(215) ist das aelteste Bit)
            if sr(209) = '1' and sr(182) = '1' and sr(115) = '1' and sr(88) = '1' and
               sr(196) = '0' and sr(149) = '0' and sr(101) = '0' and 
               sr(68)  = '0' and sr(41)  = '0' and sr(14)  = '0' then
                preamble_detected_o <= '1';
            else
                preamble_detected_o <= '0';
            end if;
        end if;
    end process;
end architecture rtl;