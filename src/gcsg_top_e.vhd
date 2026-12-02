--! @file  gcsg_top_e.vhd
--! @brief  Entity of the top level
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;
LIBRARY work;
  USE work.gcsg_pkg.ALL;

--! @brief The whole design: pendulum, UART, registers, sine and VGA
ENTITY gcsg_top_e IS
  GENERIC(
    deb_cycles_g : positive := deb_cycles_c; --! debounce time, clock periods
    us_div_g : positive := us_div_c; --! clock periods per microsecond
    timeout_bcd_g : period_t := timeout_bcd_c --! maximum period, BCD
  );
  PORT(
    clk_i : IN std_logic; --! 125 MHz clock
    rst_i : IN std_logic; --! reset button, high active, asynchronous
    sens_i : IN std_logic; --! light gate, '1' = beam blocked, asynchronous
    rx_line_i : IN std_logic; --! serial line from the PC, asynchronous
    tx_line_o : OUT std_logic; --! serial line to the PC, '1' when idle
    baud_tick_o : OUT std_logic; --! baud tick, test output for the scope
    sine_value_o : OUT sine_value_t; --! sine value of the sample now
    hsync_n_o : OUT std_logic; --! horizontal sync, low active
    vsync_n_o : OUT std_logic; --! vertical sync, low active
    red_o : OUT vga_red_t; --! red value of the pixel
    green_o : OUT vga_green_t; --! green value of the pixel
    blue_o : OUT vga_blue_t --! blue value of the pixel
  );
END gcsg_top_e;