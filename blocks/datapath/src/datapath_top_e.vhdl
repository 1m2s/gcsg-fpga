library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity datapath_top is
    port (
        clk_i    : in  std_logic;
        rst_i    : in  std_logic;
        sensor_i : in  std_logic;
        period_o : out std_logic_vector(31 downto 0);
        latch_o  : out std_logic
    );
end entity datapath_top;