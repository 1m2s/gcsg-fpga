--! @file  gcsg_pkg.vhd
--! @brief  Constants and components of the GCSG project
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;

--! @brief Constants and components of the GCSG project
PACKAGE gcsg_pkg IS

  ------------------------------------------------------------------------
  -- Constants
  ------------------------------------------------------------------------
  CONSTANT deb_cycles_c : positive := 125_000; --! debounce time, 1 ms

  ------------------------------------------------------------------------
  -- Components
  ------------------------------------------------------------------------
  COMPONENT rst_sync_e IS
    PORT(
      clk_i : IN std_logic;
      rst_i : IN std_logic;
      rst_o : OUT std_logic
    );
  END COMPONENT rst_sync_e;

  COMPONENT sens_in_e IS
    GENERIC(
      deb_cycles_g : positive := deb_cycles_c --! debounce time in clock periods
    );
    PORT(
      clk_i : IN std_logic; --! 125 MHz clock
      rst_i : IN std_logic; --! asynchronous reset, high active
      sens_i : IN std_logic; --! light gate, '1' = beam blocked
      pass_o : OUT std_logic --! high for one clock period per interruption
    );
  END COMPONENT sens_in_e;

END PACKAGE gcsg_pkg;