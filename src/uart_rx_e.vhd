--! @file  uart_rx_e.vhd
--! @brief  Entity of the UART receiver
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;
LIBRARY work;
  USE work.gcsg_pkg.ALL;

--! @brief Receives one frame: start bit, 8 data bits, stop bit
ENTITY uart_rx_e IS
  PORT(
    clk_i : IN std_logic; --! 125 MHz clock
    rst_i : IN std_logic; --! asynchronous reset, high active
    baud_tick_i : IN std_logic; --! one clock period high, 16 per bit
    rx_line_i : IN std_logic; --! serial line from the PC, asynchronous
    rx_data_o : OUT uart_byte_t; --! received byte
    rx_valid_o : OUT std_logic --! one pulse: rx_data_o is new
  );
END uart_rx_e;