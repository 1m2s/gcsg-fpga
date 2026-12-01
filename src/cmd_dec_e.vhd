--! @file  cmd_dec_e.vhd
--! @brief  Entity of the command decoder
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;
  USE ieee.numeric_std.ALL;
LIBRARY work;
  USE work.gcsg_pkg.ALL;

--! @brief Takes a command from the UART, checks it, writes or reads a register
ENTITY cmd_dec_e IS
  PORT(
    clk_i : IN std_logic; --! 125 MHz clock
    rst_i : IN std_logic; --! asynchronous reset, high active
    rx_data_i : IN uart_byte_t; --! received character, from uart_top
    rx_valid_i : IN std_logic; --! one pulse: rx_data_i is new
    reg_read_data_i : IN reg_data_t; --! content of the register at reg_addr_o
    reg_addr_ok_i : IN std_logic; --! '1': a register is at reg_addr_o
    reg_writable_i : IN std_logic; --! '1': that register can be written
    reply_ack_i : IN std_logic; --! one pulse: tx_seq has taken the reply
    reg_addr_o : OUT reg_addr_t; --! address of the register, to reg_file
    reg_write_data_o : OUT reg_data_t; --! value to write
    reg_write_enable_o : OUT std_logic; --! one pulse: write reg_write_data_o
    reply_request_o : OUT std_logic; --! '1' until reply_ack_i: a reply waits
    reply_write_o : OUT std_logic; --! '1' = reply to a write, '0' = to a read
    reply_addr_o : OUT reg_addr_t; --! address for the reply
    reply_data_o : OUT reg_data_t; --! value for the reply
    reply_error_o : OUT error_code_t --! error code, 0 = no error
  );
END cmd_dec_e;