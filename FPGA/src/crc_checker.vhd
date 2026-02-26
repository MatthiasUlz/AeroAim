library ieee;
use ieee.std_logic_1164.all;

entity crc_checker is
    port (
        clk_i        : in  std_ulogic;
        rst_i        : in  std_ulogic;
        data_i       : in  std_ulogic_vector(111 downto 0);
        data_valid_i : in  std_ulogic;
        data_o       : out std_ulogic_vector(111 downto 0);
        data_valid_o : out std_ulogic;
        crc_error_o  : out std_ulogic
    );
end entity crc_checker;

architecture rtl of crc_checker is
 
    -- Algorithmische Generierung des kombinatorischen XOR-Baums (Synthesizer entrollt die Schleife)
    function calc_crc(msg : std_ulogic_vector(111 downto 0)) return std_ulogic_vector is
        variable msg_var : std_ulogic_vector(111 downto 0) := msg;
        variable poly    : std_ulogic_vector(24 downto 0) := "1111111111111010000001001";
    begin
        for i in 111 downto 24 loop
            if msg_var(i) = '1' then
                msg_var(i downto i - 24) := msg_var(i downto i - 24) xor poly;
            end if;
        end loop;
        return msg_var(23 downto 0);
    end function;

begin

    process(clk_i)
        variable current_crc : std_ulogic_vector(23 downto 0);
    begin
        if rising_edge(clk_i) then
            if rst_i = '1' then
                data_o       <= (others => '0');
                data_valid_o <= '0';
                crc_error_o  <= '0';
            else
                -- Standardwerte: Impulse nach einem Taktzyklus zuruecksetzen
                data_valid_o <= '0';
                crc_error_o  <= '0';

                if data_valid_i = '1' then
                    -- Original-Datenwort zur Weitergabe durchreichen
                    data_o <= data_i;
                    
                    -- Kombinatorische CRC-Berechnung ausfuehren
                    current_crc := calc_crc(data_i);
                    
                    -- Auswertung des Restwertes (Syndrom)
                    if current_crc = "000000000000000000000000" then
                        data_valid_o <= '1';
                    else
                        crc_error_o  <= '1';
                    end if;
                end if;
            end if;
        end if;
    end process;

end architecture rtl;