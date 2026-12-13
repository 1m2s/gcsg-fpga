--! @file  gcsg_top_e.vhd
--! @brief  Entity of the group top level
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;
LIBRARY work;
  USE work.gcsg_pkg.ALL;

--! @brief The blocks of the group, connected: pendulum, UART and
--!        Registers so far
ENTITY gcsg_top_e IS
  PORT(
    clk_i : IN std_logic; --! 125 MHz clock
    rst_i : IN std_logic; --! reset button, high active, asynchronous
    sensor_i : IN std_logic; --! light gate, asynchronous
    rx_i : IN std_logic; --! serial line from the PC, asynchronous
    tx_o : OUT std_logic; --! serial line to the PC, '1' when idle
    test_o : OUT std_logic; --! test monitor of the UART, for the scope
    err_o : OUT std_logic --! one pulse: invalid command to Registers
  );
END gcsg_top_e;
