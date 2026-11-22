--! @file  baud_gen_e.vhd
--! @brief  Entity of the baud generator
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;
LIBRARY work;
  USE work.gcsg_pkg.ALL;

--! @brief Gives the baud tick for the UART, 16 per bit
ENTITY baud_gen_e IS
  PORT(
    clk_i : IN std_logic; --! 125 MHz clock
    rst_i : IN std_logic; --! asynchronous reset, high active
    baud_select_i : IN std_logic; --! '0' = 9600 baud, '1' = 19200 baud
    baud_tick_o : OUT std_logic --! one clock period high, 16 per bit
  );
END baud_gen_e;