--! @file  per_meas_e.vhd
--! @brief  Entity of the period measurement
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;
  USE ieee.numeric_std.ALL;
LIBRARY work;
  USE work.gcsg_pkg.ALL;

--! @brief Measures the pendulum period in microseconds
ENTITY per_meas_e IS
  GENERIC(
    us_div_g : positive := us_div_c; --! clock periods per microsecond
    timeout_bcd_g : period_t := timeout_bcd_c --! maximum period, BCD
  );
  PORT(
    clk_i : IN std_logic; --! 125 MHz clock
    rst_i : IN std_logic; --! asynchronous reset, high active
    pass_i : IN std_logic; --! one pulse per passage, from sens_in
    period_o : OUT period_t; --! last period in microseconds, BCD
    per_valid_o : OUT std_logic; --! one pulse: period_o is new
    timeout_o : OUT std_logic --! one pulse: no period within the limit
  );
END per_meas_e;