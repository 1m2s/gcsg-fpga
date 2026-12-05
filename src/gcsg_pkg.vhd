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
  --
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
  CONSTANT reg_width_c : positive := 8; --! bits of one register
  CONSTANT reg_addr_width_c : positive := 8; --! bits of a register address
  CONSTANT ctrl_bit_count_c : positive := 4; --! bits of CTRL that are stored
  -- the next four constants are bit numbers in CTRL
  CONSTANT ctrl_stream_bit_c : natural := 0; --! '1' = sine values to the PC
  CONSTANT ctrl_baud_bit_c : natural := 1; --! '0' = 9600, '1' = 19200 baud
  CONSTANT ctrl_frequency_bit_c : natural := 2; --! '0' = 1 kHz, '1' = 2 kHz
  CONSTANT ctrl_amplitude_bit_c : natural := 3; --! '0' = full, '1' = half
  CONSTANT hex_digit_width_c : positive := 4; --! bits of one hexadecimal digit
  --
  --! added to the low bits of A to F: A has the low bits 1 and the value 10
  CONSTANT hex_letter_offset_c : positive := 9;
  CONSTANT command_length_read_c : positive := 3; --! R and 2 address digits
  CONSTANT command_length_write_c : positive := 5; --! W and 4 digits
  --
  --! most characters before CR, a command with more gets the error E3
  CONSTANT command_length_max_c : positive := command_length_write_c;
  CONSTANT command_addr_digits_c : positive := 2; --! digits of the address
  CONSTANT error_code_width_c : positive := 3; --! bits of an error code
  CONSTANT reply_digit_count_c : positive := 4; --! digits of the reply W or R
  CONSTANT error_digit_count_c : positive := 1; --! digits of the reply E
  --
  --! characters of a message that are no digits: the letter, CR and LF
  CONSTANT message_frame_chars_c : positive := 3;
  --! characters of the longest message, P: 7 digits and the 3 others
  CONSTANT message_length_max_c : positive :=
    bcd_digit_count_c + message_frame_chars_c;
  CONSTANT sine_width_c : positive := 8; --! bits of one sine value
  CONSTANT sine_samples_c : positive := 32; --! samples in one sine period
  --
  --! clock periods per sample at 1 kHz: 125 MHz / (32 * 1 kHz), rounded
  CONSTANT sample_div_1khz_c : positive := 3906;
  --! clock periods per sample at 2 kHz: 125 MHz / (32 * 2 kHz), rounded
  CONSTANT sample_div_2khz_c : positive := 1953;
  CONSTANT vga_pixel_div_c : positive := 5; --! clock periods per pixel
  -- one line: visible part, front porch, HSYNC pulse, back porch in pixels
  CONSTANT vga_line_visible_c : positive := 640; --! visible pixels
  CONSTANT vga_line_front_c : positive := 16; --! pixels of the front porch
  CONSTANT vga_line_sync_c : positive := 96; --! pixels of the HSYNC pulse
  CONSTANT vga_line_back_c : positive := 48; --! pixels of the back porch
  --
  --! pixels of one line, 800
  CONSTANT vga_line_total_c : positive := vga_line_visible_c +
    vga_line_front_c + vga_line_sync_c + vga_line_back_c;
  --! first pixel of the HSYNC pulse, 656
  CONSTANT vga_line_sync_first_c : positive :=
    vga_line_visible_c + vga_line_front_c;
  --! last pixel of the HSYNC pulse, 751
  CONSTANT vga_line_sync_last_c : positive :=
    vga_line_sync_first_c + vga_line_sync_c - 1;
  -- one frame: visible part, front porch, VSYNC pulse, back porch in lines
  CONSTANT vga_frame_visible_c : positive := 480; --! visible lines
  CONSTANT vga_frame_front_c : positive := 10; --! lines of the front porch
  CONSTANT vga_frame_sync_c : positive := 2; --! lines of the VSYNC pulse
  CONSTANT vga_frame_back_c : positive := 33; --! lines of the back porch
  --
  --! lines of one frame, 525
  CONSTANT vga_frame_total_c : positive := vga_frame_visible_c +
    vga_frame_front_c + vga_frame_sync_c + vga_frame_back_c;
  --! first line of the VSYNC pulse, 490
  CONSTANT vga_frame_sync_first_c : positive :=
    vga_frame_visible_c + vga_frame_front_c;
  --! last line of the VSYNC pulse, 491
  CONSTANT vga_frame_sync_last_c : positive :=
    vga_frame_sync_first_c + vga_frame_sync_c - 1;
  CONSTANT vga_red_width_c : positive := 5; --! bits of red on the board
  CONSTANT vga_green_width_c : positive := 6; --! bits of green on the board
  CONSTANT vga_blue_width_c : positive := 5; --! bits of blue on the board
  CONSTANT vga_count_width_c : positive := 10; --! bits of the pixel count
  CONSTANT sine_index_width_c : positive := 5; --! bits of a table place
  --
  --! 1 kHz: one table value is 2**3 = 8 pixels wide, a period 256 pixels
  CONSTANT vga_step_shift_1khz_c : natural := 3;
  --! 2 kHz: one table value is 2**2 = 4 pixels wide, a period 128 pixels
  CONSTANT vga_step_shift_2khz_c : natural := 2;
  CONSTANT vga_axis_line_c : positive := 240; --! line of the axis, the middle
  CONSTANT sine_middle_full_c : positive := 128; --! middle value, full
  CONSTANT sine_middle_half_c : positive := 64; --! middle value, half

  ------------------------------------------------------------------------
  -- Types
  ------------------------------------------------------------------------
  --! @brief Period in microseconds as BCD, digit 0 in bits 3 to 0
  SUBTYPE period_t IS std_logic_vector(per_width_c - 1 DOWNTO 0);
  --! @brief One byte of the UART, bit 0 is sent first
  SUBTYPE uart_byte_t IS std_logic_vector(uart_data_bits_c - 1 DOWNTO 0);
  --! @brief Content of one register
  SUBTYPE reg_data_t IS std_logic_vector(reg_width_c - 1 DOWNTO 0);
  --! @brief Address of one register
  SUBTYPE reg_addr_t IS std_logic_vector(reg_addr_width_c - 1 DOWNTO 0);
  --! @brief The stored bits of CTRL, bit 0 is STREAM
  SUBTYPE ctrl_bits_t IS std_logic_vector(ctrl_bit_count_c - 1 DOWNTO 0);
  --! @brief Value of one hexadecimal digit, 0 to 15
  SUBTYPE hex_digit_t IS std_logic_vector(hex_digit_width_c - 1 DOWNTO 0);
  --! @brief Error code of a command, the digit in the reply E, 0 is no error
  SUBTYPE error_code_t IS std_logic_vector(error_code_width_c - 1 DOWNTO 0);
  --! @brief One sine value, unsigned, 0 to 255
  SUBTYPE sine_value_t IS std_logic_vector(sine_width_c - 1 DOWNTO 0);
  --! @brief The sine values of one period, sample 0 first
  TYPE sine_table_t IS ARRAY (0 TO sine_samples_c - 1) OF sine_value_t;
  --! @brief Pixel in a line, 0 to 799, the pixels 0 to 639 are visible
  SUBTYPE vga_pixel_count_t IS integer RANGE 0 TO vga_line_total_c - 1;
  --! @brief Line in a frame, 0 to 524, the lines 0 to 479 are visible
  SUBTYPE vga_line_count_t IS integer RANGE 0 TO vga_frame_total_c - 1;
  --! @brief Red value of one pixel
  SUBTYPE vga_red_t IS std_logic_vector(vga_red_width_c - 1 DOWNTO 0);
  --! @brief Green value of one pixel
  SUBTYPE vga_green_t IS std_logic_vector(vga_green_width_c - 1 DOWNTO 0);
  --! @brief Blue value of one pixel
  SUBTYPE vga_blue_t IS std_logic_vector(vga_blue_width_c - 1 DOWNTO 0);

  -- this constant needs period_t, so it stands below the type
  CONSTANT timeout_bcd_c : period_t := x"4000000"; --! 4 s in BCD
  -- these constants need reg_addr_t and reg_data_t
  CONSTANT reg_addr_id_c : reg_addr_t := x"00"; --! address of ID
  CONSTANT reg_addr_ctrl_c : reg_addr_t := x"01"; --! address of CTRL
  CONSTANT reg_id_value_c : reg_data_t := x"47"; --! content of ID, character G
  -- ASCII codes of the characters of a command, they need uart_byte_t
  CONSTANT char_cr_c : uart_byte_t := x"0D"; --! CR, ends a command
  CONSTANT char_lf_c : uart_byte_t := x"0A"; --! LF, ignored
  CONSTANT char_upper_w_c : uart_byte_t := x"57"; --! W, write
  CONSTANT char_lower_w_c : uart_byte_t := x"77"; --! w
  CONSTANT char_upper_r_c : uart_byte_t := x"52"; --! R, read
  CONSTANT char_lower_r_c : uart_byte_t := x"72"; --! r
  CONSTANT char_0_c : uart_byte_t := x"30"; --! 0, first of the digits 0 to 9
  CONSTANT char_9_c : uart_byte_t := x"39"; --! 9, last of the digits 0 to 9
  CONSTANT char_upper_a_c : uart_byte_t := x"41"; --! A, first of A to F
  CONSTANT char_upper_f_c : uart_byte_t := x"46"; --! F, last of A to F
  CONSTANT char_lower_a_c : uart_byte_t := x"61"; --! a, first of a to f
  CONSTANT char_lower_f_c : uart_byte_t := x"66"; --! f, last of a to f
    -- first character of a message to the PC, W and R stand above
  CONSTANT char_upper_p_c : uart_byte_t := x"50"; --! P, a period
  CONSTANT char_upper_t_c : uart_byte_t := x"54"; --! T, a timeout
  CONSTANT char_upper_e_c : uart_byte_t := x"45"; --! E, a rejected command
  -- error codes, they need error_code_t
  CONSTANT error_code_none_c : error_code_t := "000"; --! no error
  CONSTANT error_code_unknown_c : error_code_t := "001"; --! E1, not W or R
  CONSTANT error_code_syntax_c : error_code_t := "010"; --! E2, length or digit
  CONSTANT error_code_too_long_c : error_code_t := "011"; --! E3, too long
  CONSTANT error_code_address_c : error_code_t := "100"; --! E4, no register
  CONSTANT error_code_range_c : error_code_t := "101"; --! E5, out of range
  CONSTANT error_code_read_only_c : error_code_t := "110"; --! E6, read only
  -- the sine table needs sine_table_t
  --! value of sample k: round(128 + 127 * sin(2 * pi * k / 32))
  CONSTANT sine_table_c : sine_table_t := (
    x"80", x"99", x"B1", x"C7", x"DA", x"EA", x"F5", x"FD", -- samples 0 to 7
    x"FF", x"FD", x"F5", x"EA", x"DA", x"C7", x"B1", x"99", -- 8 to 15
    x"80", x"67", x"4F", x"39", x"26", x"16", x"0B", x"03", -- 16 to 23
    x"01", x"03", x"0B", x"16", x"26", x"39", x"4F", x"67" -- 24 to 31
  );
  -- the colours of the axis need the colour types: a dark grey
  CONSTANT vga_axis_red_c : vga_red_t := "01000"; --! red of the axis
  CONSTANT vga_axis_green_c : vga_green_t := "010000"; --! green of the axis
  CONSTANT vga_axis_blue_c : vga_blue_t := "01000"; --! blue of the axis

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

  COMPONENT reg_file_e IS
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
  END COMPONENT reg_file_e;

  COMPONENT cmd_dec_e IS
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
  END COMPONENT cmd_dec_e;

  COMPONENT tx_seq_e IS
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
  END COMPONENT tx_seq_e;

  COMPONENT sine_gen_e IS
    PORT(
      clk_i : IN std_logic; --! 125 MHz clock
      rst_i : IN std_logic; --! asynchronous reset, high active
      frequency_select_i : IN std_logic; --! '0' = 1 kHz, '1' = 2 kHz
      amplitude_select_i : IN std_logic; --! '0' = full, '1' = half
      sine_value_o : OUT sine_value_t --! sine value of the sample now
    );
  END COMPONENT sine_gen_e;

  COMPONENT vga_sync_e IS
    PORT(
      clk_i : IN std_logic; --! 125 MHz clock
      rst_i : IN std_logic; --! asynchronous reset, high active
      hsync_n_o : OUT std_logic; --! horizontal sync, low active
      vsync_n_o : OUT std_logic; --! vertical sync, low active
      black_o : OUT std_logic; --! '1': the pixel now is not visible
      line_count_o : OUT vga_line_count_t; --! line now in the frame
      pixel_count_o : OUT vga_pixel_count_t --! pixel now in the line
    );
  END COMPONENT vga_sync_e;

  COMPONENT vga_image_e IS
    PORT(
      clk_i : IN std_logic; --! 125 MHz clock
      rst_i : IN std_logic; --! asynchronous reset, high active
      line_count_i : IN vga_line_count_t; --! line now in the frame
      pixel_count_i : IN vga_pixel_count_t; --! pixel now in the line
      black_i : IN std_logic; --! '1': the pixel now is not visible
      frequency_select_i : IN std_logic; --! '0' = 1 kHz, '1' = 2 kHz
      amplitude_select_i : IN std_logic; --! '0' = full, '1' = half
      red_o : OUT vga_red_t; --! red value of the pixel
      green_o : OUT vga_green_t; --! green value of the pixel
      blue_o : OUT vga_blue_t --! blue value of the pixel
    );
  END COMPONENT vga_image_e;

  COMPONENT gcsg_top_e IS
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
  END COMPONENT gcsg_top_e;
  
END PACKAGE gcsg_pkg;
