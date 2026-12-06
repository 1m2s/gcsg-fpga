library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

architecture rtl of bcd_counter is
    constant C_US_TICKS : integer := G_CLK_FREQ_HZ / 1_000_000; -- 125 cycles = 1 us

    signal us_cnt_s : integer range 0 to C_US_TICKS - 1 := 0;
    signal us_tick_s : std_logic := '0';

    type t_bcd_array is array (0 to 7) of unsigned(3 downto 0);
    signal digits_s : t_bcd_array := (others => (others => '0'));
begin
    process (clk_i, rst_i)
    begin
        if rst_i = '1' then
            us_cnt_s  <= 0;
            us_tick_s <= '0';
            digits_s  <= (others => (others => '0'));
        elsif rising_edge(clk_i) then
            if clr_i = '1' then
                us_cnt_s  <= 0;
                us_tick_s <= '0';
                digits_s  <= (others => (others => '0'));
            elsif en_i = '1' then
                if us_cnt_s = C_US_TICKS - 1 then
                    us_cnt_s  <= 0;
                    us_tick_s <= '1';
                else
                    us_cnt_s  <= us_cnt_s + 1;
                    us_tick_s <= '0';
                end if;

                if us_tick_s = '1' then
                    for i in 0 to 7 loop
                        if digits_s(i) = 9 then
                            digits_s(i) <= (others => '0');
                        else
                            digits_s(i) <= digits_s(i) + 1;
                            exit;
                        end if;
                    end loop;
                end if;
            else
                us_tick_s <= '0';
            end if;
        end if;
    end process;

    bcd_o <= std_logic_vector(digits_s(7)) &
             std_logic_vector(digits_s(6)) &
             std_logic_vector(digits_s(5)) &
             std_logic_vector(digits_s(4)) &
             std_logic_vector(digits_s(3)) &
             std_logic_vector(digits_s(2)) &
             std_logic_vector(digits_s(1)) &
             std_logic_vector(digits_s(0));
end architecture rtl;