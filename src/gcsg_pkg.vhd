--! @file  gcsg_pkg.vhd
--! @brief  Constants, types and components of the group top level
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;
LIBRARY work;
  USE work.uart_p.ALL;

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

  ------------------------------------------------------------------------
  -- Types
  ------------------------------------------------------------------------
  --! @brief Period in microseconds as BCD, digit 0 in bits 3 to 0
  SUBTYPE period_t IS std_logic_vector(per_width_c - 1 DOWNTO 0);
  --! @brief One byte of the UART, the width comes from the package uart_p
  SUBTYPE uart_byte_t IS std_logic_vector(uart_width_c - 1 DOWNTO 0);

  -- values for the inputs of the UART whose source block is not here yet
  CONSTANT baud_select_9600_c : std_logic := '0'; --! reg_bit_i: 9600 baud
  CONSTANT tx_start_none_c : std_logic := '0'; --! start_tx_i: never a start
  CONSTANT tx_byte_none_c : uart_byte_t := (OTHERS => '0'); --! ascii_i: 0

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

  COMPONENT gcsg_top_e IS
    PORT(
      clk_i : IN std_logic; --! 125 MHz clock
      rst_i : IN std_logic; --! reset button, high active, asynchronous
      sensor_i : IN std_logic; --! light gate, asynchronous
      rx_i : IN std_logic; --! serial line from the PC, asynchronous
      tx_o : OUT std_logic; --! serial line to the PC, '1' when idle
      test_o : OUT std_logic --! test monitor of the UART, for the scope
    );
  END COMPONENT gcsg_top_e;

END PACKAGE gcsg_pkg;
