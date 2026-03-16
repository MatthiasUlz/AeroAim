library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity uart_serializer is
    port (
        clk_i        : in  std_ulogic;
        rst_i        : in  std_ulogic;
        data_i       : in  std_ulogic_vector(111 downto 0);
        data_valid_i : in  std_ulogic;
        tx_busy_i    : in  std_ulogic;
        tx_data_o    : out std_ulogic_vector(7 downto 0);
        tx_start_o   : out std_ulogic
    );
end entity uart_serializer;

architecture rtl of uart_serializer is

    type state_t is (IDLE, SEND_BYTE, WAIT_ACK, WAIT_DONE);
    signal state    : state_t;
    
    signal sr       : std_ulogic_vector(111 downto 0);
    signal byte_cnt : integer range 0 to 16;

begin

    process(clk_i)
    begin
        if rising_edge(clk_i) then
            if rst_i = '1' then
                state      <= IDLE;
                sr         <= (others => '0');
                byte_cnt   <= 0;
                tx_data_o  <= (others => '0');
                tx_start_o <= '0';
            else
                case state is
                    when IDLE =>
                        tx_start_o <= '0';
                        if data_valid_i = '1' then
                            sr       <= data_i;
                            byte_cnt <= 16;
                            state    <= SEND_BYTE;
                        end if;

                    when SEND_BYTE =>
                        if tx_busy_i = '0' then
                            if byte_cnt = 16 then
                                tx_data_o <= x"1A";
                            elsif byte_cnt = 15 then
                                tx_data_o <= x"33";
                            else
                                -- MSB (Most Significant Byte) zuerst senden
                                tx_data_o  <= sr(111 downto 104);
                            end if;

                            tx_start_o <= '1';
                            state      <= WAIT_ACK;
                        end if;

                    when WAIT_ACK =>
                        -- Warten, bis der UART den Startbefehl verarbeitet hat
                        if tx_busy_i = '1' then
                            tx_start_o <= '0';
                            state      <= WAIT_DONE;
                        end if;

                    when WAIT_DONE =>
                        -- Warten, bis das Byte vollstaendig gesendet wurde
                        if tx_busy_i = '0' then
                            if byte_cnt <= 14 then
                                -- Schieberegister um 8 Bit nach links schieben
                                sr <= sr(103 downto 0) & "00000000";
                            end if;
                            
                            if byte_cnt = 1 then
                                state <= IDLE;
                            else
                                byte_cnt <= byte_cnt - 1;
                                state    <= SEND_BYTE;
                            end if;
                        end if;

                    when others =>
                        state <= IDLE;
                end case;
            end if;
        end if;
    end process;

end architecture rtl;