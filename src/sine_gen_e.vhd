--! @file  sine_gen_e.vhd
--! @brief  Entity of the sine generator
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;
LIBRARY work;
  USE work.gcsg_pkg.ALL;

--! @brief Gives the sine values of a table, 32 values in one period
ENTITY sine_gen_e IS
  PORT(
    clk_i : IN std_logic; --! 125 MHz clock
    rst_i : IN std_logic; --! asynchronous reset, high active
    frequency_select_i : IN std_logic; --! '0' = 1 kHz, '1' = 2 kHz
    amplitude_select_i : IN std_logic; --! '0' = full, '1' = half
    sine_value_o : OUT sine_value_t --! sine value of the sample now
  );
END sine_gen_e;