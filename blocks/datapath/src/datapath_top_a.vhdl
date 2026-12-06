library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

architecture rtl of datapath_top is
    signal fall_s    : std_logic;
    signal cnt_en_s  : std_logic;
    signal cnt_clr_s : std_logic;
begin
    u_debounce : entity work.gpio_debounce
        generic map (
            G_CLK_FREQ_HZ => 125_000_000,
            G_DEBOUNCE_US => 1000
        )
        port map (
            clk_i  => clk_i,
            rst_i  => rst_i,
            raw_i  => sensor_i,
            deb_o  => open,
            fall_o => fall_s
        );

    u_fsm : entity work.tof_control_fsm
        port map (
            clk_i     => clk_i,
            rst_i     => rst_i,
            fall_i    => fall_s,
            cnt_en_o  => cnt_en_s,
            cnt_clr_o => cnt_clr_s,
            latch_o   => latch_o
        );

    u_counter : entity work.bcd_counter
        generic map (
            G_CLK_FREQ_HZ => 125_000_000
        )
        port map (
            clk_i => clk_i,
            rst_i => rst_i,
            en_i  => cnt_en_s,
            clr_i => cnt_clr_s,
            bcd_o => period_o
        );
end architecture rtl;