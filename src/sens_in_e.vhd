--! @file  sens_in_e.vhd
--! @brief  Entity of the sensor input (light gate)
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;
LIBRARY work;
  USE work.gcsg_pkg.ALL;

--! @brief Gives one pulse per interruption of the light gate
ENTITY sens_in_e IS
  GENERIC(
    deb_cycles_g : positive := deb_cycles_c --! debounce time in clock periods
  );
  PORT(
    clk_i : IN std_logic; --! 125 MHz clock
    rst_i : IN std_logic; --! asynchronous reset, high active
    sens_i : IN std_logic; --! light gate, '1' = beam blocked
    pass_o : OUT std_logic --! high for one clock period per interruption
  );
END sens_in_e;