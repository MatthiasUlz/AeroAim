library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity uart_tx is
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
end uart_tx;

architecture Behavioral of uart_tx is
    constant BIT_TMR_MAX : integer := CLK_FREQ / BAUD_RATE;
    
    type state_type is (IDLE, START_BIT, TRANSFER, STOP_BIT);
    signal state : state_type := IDLE;

    signal bit_timer : integer range 0 to BIT_TMR_MAX - 1 := 0;
    signal bit_index : integer range 0 to 7 := 0;
    signal data_reg  : std_ulogic_vector(7 downto 0) := (others => '0');
begin
    process(clk_i)
    begin
        if rising_edge(clk_i) then
            if rst_i = '1' then
                state <= IDLE;
                tx_o <= '1'; 
                tx_busy_o <= '0';
                bit_timer <= 0;
            else
                case state is
                    when IDLE =>
                        tx_o <= '1';
                        tx_busy_o <= '0';
                        bit_timer <= 0;
                        if tx_start_i = '1' then
                            data_reg <= tx_data_i;
                            state <= START_BIT;
                            tx_busy_o <= '1';
                        end if;

                    when START_BIT =>
                        tx_o <= '0';
                        if bit_timer = BIT_TMR_MAX - 1 then
                            bit_timer <= 0;
                            state <= TRANSFER;
                            bit_index <= 0;
                        else
                            bit_timer <= bit_timer + 1;
                        end if;

                    when TRANSFER =>
                        tx_o <= data_reg(bit_index);
                        if bit_timer = BIT_TMR_MAX - 1 then
                            bit_timer <= 0;
                            if bit_index = 7 then
                                state <= STOP_BIT;
                            else
                                bit_index <= bit_index + 1;
                            end if;
                        else
                            bit_timer <= bit_timer + 1;
                        end if;

                    when STOP_BIT =>
                        tx_o <= '1';
                        if bit_timer = BIT_TMR_MAX - 1 then
                            bit_timer <= 0;
                            state <= IDLE;
                        else
                            bit_timer <= bit_timer + 1;
                        end if;
                end case;
            end if;
        end if;
    end process;
end Behavioral;