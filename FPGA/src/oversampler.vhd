library ieee;
use ieee.std_logic_1164.all;

entity oversampler is
    port (
        clk_i    : in  std_ulogic;
        rst_i    : in  std_ulogic;
        rx_in    : in  std_ulogic;
        rx_sync_o: out std_ulogic
    );
end oversampler;

architecture rtl of oversampler is
    signal sync_ff1 : std_ulogic;
    signal sync_ff2 : std_ulogic;
begin
    process(clk_i)
    begin
        if rising_edge(clk_i) then
            if rst_i = '1' then
                sync_ff1 <= '0';
                sync_ff2 <= '0';
            else
                sync_ff1 <= rx_in;
                sync_ff2 <= sync_ff1;
            end if;
        end if;
    end process;

    rx_sync_o <= sync_ff2;
end rtl;