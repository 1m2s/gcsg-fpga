--! @file  gcsg_pkg.vhd
--! @brief  Constants, types and components of the GCSG project
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;

--! @brief Constants, types and components of the GCSG project
PACKAGE gcsg_pkg IS

  ------------------------------------------------------------------------
  -- Constants
  ------------------------------------------------------------------------
  CONSTANT deb_cycles_c : positive := 125_000; --! debounce time, 1 ms
  CONSTANT us_div_c : positive := 125; --! clock periods per microsecond
  CONSTANT bcd_digit_count_c : positive := 7; --! BCD digits of the period
  CONSTANT bcd_digit_width_c : positive := 4; --! bits of one BCD digit
  CONSTANT bcd_digit_max_c : natural := 9; --! highest value of a BCD digit
  --! bits of the period: 7 digits of 4 bits are 28 bits
  CONSTANT per_width_c : positive := bcd_digit_count_c * bcd_digit_width_c;
  --! clock periods between two baud ticks: 125 MHz / (16 * 9600), rounded
  CONSTANT baud_div_9600_c : positive := 814;
  --! clock periods between two baud ticks: 125 MHz / (16 * 19200), rounded
  CONSTANT baud_div_19200_c : positive := 407;
  --! baud ticks of one bit, the two dividers above are made for 16
  CONSTANT baud_ticks_per_bit_c : positive := 16;
    --! baud ticks to the middle of a bit, half of baud_ticks_per_bit_c
  CONSTANT baud_ticks_half_bit_c : positive := 8;
  CONSTANT uart_data_bits_c : positive := 8; --! data bits of one frame

  ------------------------------------------------------------------------
  -- Types
  ------------------------------------------------------------------------
  --! @brief Period in microseconds as BCD, digit 0 in bits 3 to 0
  SUBTYPE period_t IS std_logic_vector(per_width_c - 1 DOWNTO 0);
  --! @brief One byte of the UART, bit 0 is sent first
  SUBTYPE uart_byte_t IS std_logic_vector(uart_data_bits_c - 1 DOWNTO 0);

  -- this constant needs period_t, so it stands below the type
  CONSTANT timeout_bcd_c : period_t := x"4000000"; --! 4 s in BCD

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

  COMPONENT sens_in_e IS
    GENERIC(
      deb_cycles_g : positive := deb_cycles_c --! debounce time in clock periods
    );
    PORT(
      clk_i : IN std_logic; --! 125 MHz clock
      rst_i : IN std_logic; --! asynchronous reset, high active
      sens_i : IN std_logic; --! light gate, '1' = beam blocked
      pass_o : OUT std_logic --! high for one clock period per interruption
    );
  END COMPONENT sens_in_e;

  COMPONENT per_meas_e IS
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
  END COMPONENT per_meas_e;

  COMPONENT baud_gen_e IS
    PORT(
      clk_i : IN std_logic; --! 125 MHz clock
      rst_i : IN std_logic; --! asynchronous reset, high active
      baud_select_i : IN std_logic; --! '0' = 9600 baud, '1' = 19200 baud
      baud_tick_o : OUT std_logic --! one clock period high, 16 per bit
    );
  END COMPONENT baud_gen_e;

  COMPONENT uart_tx_e IS
    PORT(
      clk_i : IN std_logic; --! 125 MHz clock
      rst_i : IN std_logic; --! asynchronous reset, high active
      baud_tick_i : IN std_logic; --! one clock period high, 16 per bit
      tx_data_i : IN uart_byte_t; --! byte to send
      tx_start_i : IN std_logic; --! one pulse: send tx_data_i
      tx_line_o : OUT std_logic; --! serial line, '1' when idle
      tx_done_o : OUT std_logic --! one pulse: the byte is sent
    );
  END COMPONENT uart_tx_e;

  COMPONENT uart_rx_e IS
    PORT(
      clk_i : IN std_logic; --! 125 MHz clock
      rst_i : IN std_logic; --! asynchronous reset, high active
      baud_tick_i : IN std_logic; --! one clock period high, 16 per bit
      rx_line_i : IN std_logic; --! serial line from the PC, asynchronous
      rx_data_o : OUT uart_byte_t; --! received byte
      rx_valid_o : OUT std_logic --! one pulse: rx_data_o is new
    );
  END COMPONENT uart_rx_e;


  COMPONENT uart_top_e IS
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
  END COMPONENT uart_top_e;
END PACKAGE gcsg_pkg;