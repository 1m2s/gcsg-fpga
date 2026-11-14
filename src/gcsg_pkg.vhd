--! @file  gcsg_pkg.vhd
--! @brief  Components and constants of the GCSG
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;

PACKAGE gcsg_pkg IS

  COMPONENT rst_sync_e
    PORT(
      clk_i : IN std_logic;
      rst_i : IN std_logic;
      rst_o : OUT std_logic
    );
  END COMPONENT;

END gcsg_pkg;
