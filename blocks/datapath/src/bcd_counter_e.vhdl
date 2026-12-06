library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity bcd_counter is
    generic (
        G_CLK_FREQ_HZ : integer := 125_000_000
    );
    port (
        clk_i    : in  std_logic;
        rst_i    : in  std_logic;
        en_i     : in  std_logic;
        clr_i    : in  std_logic;
        bcd_o    : out std_logic_vector(31 downto 0)
    );
end entity bcd_counter;