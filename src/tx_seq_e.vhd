--! @file  tx_seq_e.vhd
--! @brief  Entity of the TX sequencer
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;
  USE ieee.numeric_std.ALL;
LIBRARY work;
  USE work.gcsg_pkg.ALL;

--! @brief Chooses the next message and gives its characters to the UART
ENTITY tx_seq_e IS
  PORT(
    clk_i : IN std_logic; --! 125 MHz clock
    rst_i : IN std_logic; --! asynchronous reset, high active
    period_i : IN period_t; --! last period in microseconds, BCD
    per_valid_i : IN std_logic; --! one pulse: period_i is new
    timeout_i : IN std_logic; --! one pulse: no period within the limit
    reply_request_i : IN std_logic; --! '1' until reply_ack_o: a reply waits
    reply_write_i : IN std_logic; --! '1' = reply to a write, '0' = to a read
    reply_addr_i : IN reg_addr_t; --! address for the reply
    reply_data_i : IN reg_data_t; --! value for the reply
    reply_error_i : IN error_code_t; --! error code, 0 = no error
    tx_done_i : IN std_logic; --! one pulse: the byte is sent, from uart_top
    reply_ack_o : OUT std_logic; --! one pulse: the reply is sent
    tx_data_o : OUT uart_byte_t; --! byte to send, to uart_top
    tx_start_o : OUT std_logic --! one pulse: send tx_data_o
  );
END tx_seq_e;