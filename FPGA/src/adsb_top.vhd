library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity adsb_top is
    port (
        clk_i  : in  std_logic;
        rst_i  : in  std_logic;
        rx_in  : in  std_logic;
        tx_out : out std_logic
    );
end adsb_top;

architecture rtl of adsb_top is

begin
    -- Default state for UART TX (Idle is high)
    tx_out <= '1';

end rtl;