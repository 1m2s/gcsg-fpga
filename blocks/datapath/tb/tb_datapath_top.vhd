library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity tb_datapath_top is
end entity tb_datapath_top;

architecture sim of tb_datapath_top is
    constant C_CLK_PERIOD : time := 8 ns; -- 125 MHz

    signal clk_s    : std_logic := '0';
    signal rst_s    : std_logic := '1';
    signal sensor_s : std_logic := '1';
    signal period_s : std_logic_vector(31 downto 0);
    signal latch_s  : std_logic;
begin
    uut : entity work.datapath_top
        port map (
            clk_i    => clk_s,
            rst_i    => rst_s,
            sensor_i => sensor_s,
            period_o => period_s,
            latch_o  => latch_s
        );

    -- 125 MHz Clock
    clk_proc : process
    begin
        clk_s <= '0';
        wait for C_CLK_PERIOD / 2;
        clk_s <= '1';
        wait for C_CLK_PERIOD / 2;
    end process;

    -- Stimulus
    stim_proc : process
    begin
        -- Active-high reset
        rst_s    <= '1';
        sensor_s <= '1';
        wait for 100 ns;
        rst_s    <= '0';
        wait for 200 us;

        -- 1st falling edge (start of period)
        sensor_s <= '0';
        wait for 1200 us;
        sensor_s <= '1';
        wait for 2500 us;

        -- 2nd falling edge (half period)
        sensor_s <= '0';
        wait for 1200 us;
        sensor_s <= '1';
        wait for 2500 us;

        -- 3rd falling edge (full period = 7400 us)
        sensor_s <= '0';
        wait for 1200 us;
        sensor_s <= '1';
        wait for 1000 us;

        wait;
    end process;
end architecture sim;