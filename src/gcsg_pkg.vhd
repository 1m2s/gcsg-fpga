--! @file  gcsg_pkg.vhd
--! @brief  Constants, types and components of the group top level
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;
LIBRARY work;
  USE work.uart_p.ALL;
  USE work.regpkg_p.ALL;

--! @brief Constants, types and components of the group top level
PACKAGE gcsg_pkg IS

  ------------------------------------------------------------------------
  -- Constants
  ------------------------------------------------------------------------
  CONSTANT bcd_digit_count_c : positive := 8; --! BCD digits of the period
  CONSTANT bcd_digit_width_c : positive := 4; --! bits of one BCD digit
  --
  --! bits of the period: 8 digits of 4 bits are 32 bits
  CONSTANT per_width_c : positive := bcd_digit_count_c * bcd_digit_width_c;
  --
  CONSTANT register_width_c : positive := 8; --! bits of one register

  ------------------------------------------------------------------------
  -- Types
  ------------------------------------------------------------------------
  --! @brief Period in microseconds as BCD, digit 0 in bits 3 to 0
  SUBTYPE period_t IS std_logic_vector(per_width_c - 1 DOWNTO 0);
  --! @brief One byte of the UART, the width comes from the package uart_p
  SUBTYPE uart_byte_t IS std_logic_vector(uart_width_c - 1 DOWNTO 0);
  --! @brief One register of the Registers block
  SUBTYPE register_byte_t IS
    std_logic_vector(register_width_c - 1 DOWNTO 0);

  -- bits of the period that go into one register each, byte 0 is the
  -- lowest byte: bits 7 to 0, 15 to 8, 23 to 16 and 31 to 24
  SUBTYPE period_byte_0_range_t IS natural
    RANGE 1 * register_width_c - 1 DOWNTO 0 * register_width_c;
  SUBTYPE period_byte_1_range_t IS natural
    RANGE 2 * register_width_c - 1 DOWNTO 1 * register_width_c;
  SUBTYPE period_byte_2_range_t IS natural
    RANGE 3 * register_width_c - 1 DOWNTO 2 * register_width_c;
  SUBTYPE period_byte_3_range_t IS natural
    RANGE 4 * register_width_c - 1 DOWNTO 3 * register_width_c;

  -- place of each read-only register in ro_regs_i of the Registers block:
  -- place 0 is the address 0x8, place 7 is the address 0xF
  CONSTANT ro_place_status_c : natural := 0; --! 0x8 STATUS
  CONSTANT ro_place_period_byte_0_c : natural := 1; --! 0x9 PERIOD_0
  CONSTANT ro_place_period_byte_1_c : natural := 2; --! 0xA PERIOD_1
  CONSTANT ro_place_period_byte_2_c : natural := 3; --! 0xB PERIOD_2
  CONSTANT ro_place_period_byte_3_c : natural := 4; --! 0xC PERIOD_3
  CONSTANT ro_place_sine_sample_c : natural := 5; --! 0xD SINE_SAMPLE
  CONSTANT ro_place_reserved_e_c : natural := 6; --! 0xE reserved
  CONSTANT ro_place_reserved_f_c : natural := 7; --! 0xF reserved

  -- values for the inputs whose source block is not here yet
  CONSTANT baud_select_9600_c : std_logic := '0'; --! reg_bit_i: 9600 baud
  --! read-only register without a source: 0
  CONSTANT ro_value_none_c : register_byte_t := (OTHERS => '0');

  ------------------------------------------------------------------------
  -- Components
  ------------------------------------------------------------------------
  COMPONENT rst_sync_e IS
    PORT(
      clk_i : IN std_logic;
      rst_i : IN std_logic;
      rst_o : OUT std_logic
    );
  END COMPONENT rst_sync_e;

  COMPONENT datapath_top IS
    PORT(
      clk_i : IN std_logic; --! 125 MHz clock
      rst_i : IN std_logic; --! asynchronous reset, high active
      sensor_i : IN std_logic; --! light gate, asynchronous
      period_o : OUT period_t; --! running count in microseconds, BCD
      latch_o : OUT std_logic --! one pulse: period_o is one whole period
    );
  END COMPONENT datapath_top;

  COMPONENT uart_top_br_e IS
    PORT(
      clk_i : IN std_logic; --! 125 MHz clock
      rst_i : IN std_logic; --! asynchronous reset, high active
      rx_i : IN std_logic; --! serial line from the PC, asynchronous
      tx_o : OUT std_logic; --! serial line to the PC, '1' when idle
      start_tx_i : IN std_logic; --! one pulse: send ascii_i
      reg_bit_i : IN std_logic; --! '0' = 9600 baud, '1' = 19200 baud
      rx_ready_o : OUT std_logic; --! one pulse: ascii_o is new
      tx_ready_o : OUT std_logic; --! one pulse: the byte is sent
      test_o : OUT std_logic; --! test monitor of the receiver
      ascii_i : IN uart_byte_t; --! byte to send
      ascii_o : OUT uart_byte_t --! received byte
    );
  END COMPONENT uart_top_br_e;

  COMPONENT regblock_e IS
    PORT(
      clk_i : IN std_logic; --! 125 MHz clock
      rst_i : IN std_logic; --! asynchronous reset, high active
      rx_data_i : IN register_byte_t; --! received character
      rx_valid_i : IN std_logic; --! one pulse: rx_data_i is new
      tx_busy_i : IN std_logic; --! '1': the transmitter took the byte
      tx_data_o : OUT register_byte_t; --! character of the reply
      tx_start_o : OUT std_logic; --! one pulse: send tx_data_o
      ro_regs_i : IN ro_array_t; --! read-only registers 0x8 to 0xF
      rw_regs_o : OUT rw_array_t; --! read/write registers 0x0 to 0x7
      err_o : OUT std_logic --! one pulse: invalid command
    );
  END COMPONENT regblock_e;

  COMPONENT gcsg_top_e IS
    PORT(
      clk_i : IN std_logic; --! 125 MHz clock
      rst_i : IN std_logic; --! reset button, high active, asynchronous
      sensor_i : IN std_logic; --! light gate, asynchronous
      rx_i : IN std_logic; --! serial line from the PC, asynchronous
      tx_o : OUT std_logic; --! serial line to the PC, '1' when idle
      test_o : OUT std_logic; --! test monitor of the UART, for the scope
      err_o : OUT std_logic --! one pulse: invalid command to Registers
    );
  END COMPONENT gcsg_top_e;

END PACKAGE gcsg_pkg;
