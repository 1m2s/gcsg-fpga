library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity gpio_debounce is
    generic (
        G_CLK_FREQ_HZ : integer := 125_000_000;
        G_DEBOUNCE_US : integer := 1000
    );
    port (
        clk_i  : in  std_logic;
        rst_i  : in  std_logic;
        raw_i  : in  std_logic;
        deb_o  : out std_logic;
        fall_o : out std_logic
    );
end entity gpio_debounce;