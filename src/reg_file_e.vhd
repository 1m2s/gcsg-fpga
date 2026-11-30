--! @file  reg_file_e.vhd
--! @brief  Entity of the register file
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;
LIBRARY work;
  USE work.gcsg_pkg.ALL;

--! @brief Holds the registers ID and CTRL, gives the settings as single bits
ENTITY reg_file_e IS
  PORT(
    clk_i : IN std_logic; --! 125 MHz clock
    rst_i : IN std_logic; --! asynchronous reset, high active
    addr_i : IN reg_addr_t; --! address of the register
    write_data_i : IN reg_data_t; --! value to write
    write_enable_i : IN std_logic; --! one pulse: write write_data_i
    read_data_o : OUT reg_data_t; --! content of the register at addr_i
    addr_ok_o : OUT std_logic; --! '1': a register is at addr_i
    writable_o : OUT std_logic; --! '1': the register at addr_i can be written
    stream_enable_o : OUT std_logic; --! '1' = send the sine values to the PC
    baud_select_o : OUT std_logic; --! '0' = 9600 baud, '1' = 19200 baud
    frequency_select_o : OUT std_logic; --! '0' = 1 kHz, '1' = 2 kHz
    amplitude_select_o : OUT std_logic --! '0' = full, '1' = half
  );
END reg_file_e;