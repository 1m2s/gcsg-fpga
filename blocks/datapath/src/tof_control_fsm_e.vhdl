library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity tof_control_fsm is
    port (
        clk_i     : in  std_logic;
        rst_i     : in  std_logic;
        fall_i    : in  std_logic;
        cnt_en_o  : out std_logic;
        cnt_clr_o : out std_logic;
        latch_o   : out std_logic
    );
end entity tof_control_fsm;