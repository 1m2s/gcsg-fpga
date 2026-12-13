--! @file  per_hold_e.vhd
--! @brief  Entity of the period hold block
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;
LIBRARY work;
  USE work.gcsg_pkg.ALL;

--! @brief Keeps the period of the DataPath for the Registers block
ENTITY per_hold_e IS
  PORT(
    clk_i : IN std_logic; --! 125 MHz clock
    rst_i : IN std_logic; --! asynchronous reset, high active
    period_i : IN period_t; --! running count of the DataPath, BCD
    latch_i : IN std_logic; --! one pulse: period_i is one whole period
    period_o : OUT period_t; --! last whole period, BCD
    status_o : OUT register_byte_t --! value of the register STATUS
  );
END per_hold_e;
