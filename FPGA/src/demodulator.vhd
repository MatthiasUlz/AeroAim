library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity demodulator is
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
        data_o              : out std_ulogic_vector(G_DATA_BITS - 1 downto 0);
        data_valid_o        : out std_ulogic
    );
end entity demodulator;

architecture rtl of demodulator is

    type state_t is (IDLE, SAMPLE_BIT, DONE);
    signal state : state_t;

    signal bit_cnt   : integer range 0 to G_DATA_BITS;
    signal cycle_cnt : integer range 0 to G_CLKS_PER_BIT;
    
    signal sample_1  : std_ulogic;
    signal sample_2  : std_ulogic;
    signal shift_reg : std_ulogic_vector(G_DATA_BITS - 1 downto 0);

begin

    process(clk_i, rst_i)
    begin
        if rst_i = '1' then
            state        <= IDLE;
            bit_cnt      <= 0;
            cycle_cnt    <= 0;
            sample_1     <= '0';
            sample_2     <= '0';
            shift_reg    <= (others => '0');
            data_o       <= (others => '0');
            data_valid_o <= '0';
            
        elsif rising_edge(clk_i) then
            data_valid_o <= '0';

            case state is
                when IDLE =>
                    bit_cnt   <= 0;
                    cycle_cnt <= 0;
                    sample_1  <= '0';
                    sample_2  <= '0';
                    
                    if preamble_detected_i = '1' then
                        state <= SAMPLE_BIT;
                    end if;
                    
                when SAMPLE_BIT =>
                    if cycle_cnt = G_CLKS_PER_BIT - 1 then
                        cycle_cnt <= 0;
                        
                        if sample_1 = sample_2 then
                            state <= IDLE;
                        else
                            shift_reg <= shift_reg(G_DATA_BITS - 2 downto 0) & sample_1;

                            if bit_cnt = G_DATA_BITS - 1 then
                                state <= DONE;
                            else
                                bit_cnt <= bit_cnt + 1;
                            end if;
                        end if;
                    else
                        cycle_cnt <= cycle_cnt + 1;
                    end if;

                    -- Abtastung
                    if cycle_cnt = G_SAMPLE1_TICK then
                        sample_1 <= data_in;
                    end if;

                    if cycle_cnt = G_SAMPLE2_TICK then
                        sample_2 <= data_in;
                    end if;
                        
                    
                when DONE =>
                    data_o <= shift_reg;
                    data_valid_o <= '1';
                    state <= IDLE;
                    
                when others =>
                    state <= IDLE;
            end case;
        end if;
    end process;

end architecture rtl;