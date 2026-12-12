--! @file  uart_tx_e.vhd
--! @brief  Entity of the UART transmitter
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;
LIBRARY work;
  USE work.gcsg_pkg.ALL;

--! @brief Sends one byte as a frame: start bit, 8 data bits, stop bit
ENTITY uart_tx_e IS
  PORT(
    clk_i : IN std_logic; --! 125 MHz clock
    rst_i : IN std_logic; --! asynchronous reset, high active
    baud_tick_i : IN std_logic; --! one clock period high, 16 per bit
    tx_data_i : IN uart_byte_t; --! byte to send
    tx_start_i : IN std_logic; --! one pulse: send tx_data_i
    tx_line_o : OUT std_logic; --! serial line, '1' when idle
    tx_done_o : OUT std_logic --! one pulse: the byte is sent
  );
END uart_tx_e;