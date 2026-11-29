--! @file  uart_top_e.vhd
--! @brief  Entity of the UART block
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;
LIBRARY work;
  USE work.gcsg_pkg.ALL;

--! @brief The whole UART: baud generator, receiver and transmitter
ENTITY uart_top_e IS
  PORT(
    clk_i : IN std_logic; --! 125 MHz clock
    rst_i : IN std_logic; --! asynchronous reset, high active
    baud_select_i : IN std_logic; --! '0' = 9600 baud, '1' = 19200 baud
    rx_line_i : IN std_logic; --! serial line from the PC, asynchronous
    tx_data_i : IN uart_byte_t; --! byte to send
    tx_start_i : IN std_logic; --! one pulse: send tx_data_i
    rx_data_o : OUT uart_byte_t; --! received byte
    rx_valid_o : OUT std_logic; --! one pulse: rx_data_o is new
    tx_line_o : OUT std_logic; --! serial line to the PC, '1' when idle
    tx_done_o : OUT std_logic; --! one pulse: the byte is sent
    baud_tick_o : OUT std_logic --! baud tick, test output for the scope
  );
END uart_top_e;