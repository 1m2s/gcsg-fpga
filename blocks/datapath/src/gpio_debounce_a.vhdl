library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

architecture rtl of gpio_debounce is
    constant C_MAX_CNT : integer := (G_CLK_FREQ_HZ / 1_000_000) * G_DEBOUNCE_US;

    signal sync_ff1_s : std_logic := '0';
    signal sync_ff2_s : std_logic := '0';
    signal deb_s      : std_logic := '0';
    signal deb_prev_s : std_logic := '0';
    signal cnt_s      : integer range 0 to C_MAX_CNT := 0;
begin
    process (clk_i, rst_i)
    begin
        if rst_i = '1' then
            sync_ff1_s <= '0';
            sync_ff2_s <= '0';
            deb_s      <= '0';
            deb_prev_s <= '0';
            cnt_s      <= 0;
            fall_o     <= '0';
        elsif rising_edge(clk_i) then
            sync_ff1_s <= raw_i;
            sync_ff2_s <= sync_ff1_s;
            deb_prev_s <= deb_s;

            if sync_ff2_s /= deb_s then
                if cnt_s = C_MAX_CNT - 1 then
                    deb_s <= sync_ff2_s;
                    cnt_s <= 0;
                else
                    cnt_s <= cnt_s + 1;
                end if;
            else
                cnt_s <= 0;
            end if;

            if (deb_prev_s = '1') and (deb_s = '0') then
                fall_o <= '1';
            else
                fall_o <= '0';
            end if;
        end if;
    end process;

    deb_o <= deb_s;
end architecture rtl;