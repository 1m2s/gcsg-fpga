--! @file  rst _sync_e.vhd 
--! @brief  Reset synchronizer, entity
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;

--! @brief Synchronizes the release of the reset to the clock
ENTITY rst_sync_e IS
  PORT(
    clk_i : IN std_logic; --! clock
    rst_i : IN std_logic; --! reset button, asynchronis
    rst_o : OUT std_logic --! synchronized reset
  );
END rst_sync_e;