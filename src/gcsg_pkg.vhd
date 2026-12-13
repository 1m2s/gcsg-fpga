--! @file  gcsg_pkg.vhd
--! @brief  Constants, types and components of the integrated group design
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;
LIBRARY work;
  USE work.uart_p.ALL;
  USE work.regpkg_p.ALL;

--! @brief Constants, types and components of the integrated group design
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

  --! @brief The read/write registers of the Registers block, 0x0 first
  SUBTYPE register_values_t IS rw_array_t;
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

  -- CTRL is the read/write register at the address 0x0, the next three
  -- constants are bit numbers in it
  CONSTANT register_place_ctrl_c : natural := 0; --! 0x0 CTRL
  CONSTANT ctrl_baud_bit_c : natural := 1; --! '0' = 9600, '1' = 19200 baud
  CONSTANT ctrl_frequency_bit_c : natural := 2; --! '0' = 1 kHz, '1' = 2 kHz
  CONSTANT ctrl_amplitude_bit_c : natural := 3; --! '0' = full, '1' = half
  --
  --! bit number in STATUS: '1' = the period registers hold a period
  CONSTANT status_valid_bit_c : natural := 1;
  --! read-only register without a source: 0
  CONSTANT ro_value_none_c : register_byte_t := (OTHERS => '0');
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

  COMPONENT datapath_top IS
    PORT(
      clk_i : IN std_logic; --! 125 MHz clock
      rst_i : IN std_logic; --! asynchronous reset, high active
      sensor_i : IN std_logic; --! light gate, asynchronous
      period_o : OUT period_t; --! running count in microseconds, BCD
      latch_o : OUT std_logic --! one pulse: period_o is one whole period
    );
  END COMPONENT datapath_top;

  COMPONENT per_hold_e IS
    PORT(
      clk_i : IN std_logic; --! 125 MHz clock
      rst_i : IN std_logic; --! asynchronous reset, high active
      period_i : IN period_t; --! running count of the DataPath, BCD
      latch_i : IN std_logic; --! one pulse: period_i is one whole period
      period_o : OUT period_t; --! last whole period, BCD
      status_o : OUT register_byte_t --! value of the register STATUS
    );
  END COMPONENT per_hold_e;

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

  COMPONENT sine_gen_e IS
    PORT(
      clk_i : IN std_logic; -- 125 MHz clock
      rst_i : IN std_logic; -- asynchronous reset, high active
      frequency_select_i : IN std_logic; -- '0' = 1 kHz, '1' = 2 kHz
      amplitude_select_i : IN std_logic; -- '0' = full, '1' = half
      sine_value_o : OUT sine_value_t -- sine value of the sample now
    );
  END COMPONENT sine_gen_e;

  COMPONENT vga_sync_e IS
    PORT(
      clk_i : IN std_logic; -- 125 MHz clock
      rst_i : IN std_logic; -- asynchronous reset, high active
      hsync_n_o : OUT std_logic; -- horizontal sync, low active
      vsync_n_o : OUT std_logic; -- vertical sync, low active
      black_o : OUT std_logic; -- '1': the pixel now is not visible
      line_count_o : OUT vga_line_count_t; -- line now in the frame
      pixel_count_o : OUT vga_pixel_count_t -- pixel now in the line
    );
  END COMPONENT vga_sync_e;

  COMPONENT vga_image_e IS
    PORT(
      clk_i : IN std_logic; -- 125 MHz clock
      rst_i : IN std_logic; -- asynchronous reset, high active
      line_count_i : IN vga_line_count_t; -- line now in the frame
      pixel_count_i : IN vga_pixel_count_t; -- pixel now in the line
      black_i : IN std_logic; -- '1': the pixel now is not visible
      frequency_select_i : IN std_logic; -- '0' = 1 kHz, '1' = 2 kHz
      amplitude_select_i : IN std_logic; -- '0' = full, '1' = half
      red_o : OUT vga_red_t; -- red value of the pixel
      green_o : OUT vga_green_t; -- green value of the pixel
      blue_o : OUT vga_blue_t -- blue value of the pixel
    );
  END COMPONENT vga_image_e;

  COMPONENT gcsg_top_e IS
    PORT(
      clk_i : IN std_logic; --! 125 MHz clock
      rst_i : IN std_logic; --! reset button, high active, asynchronous
      sensor_i : IN std_logic; --! light gate, asynchronous
      rx_i : IN std_logic; --! serial line from the PC, asynchronous
      tx_o : OUT std_logic; --! serial line to the PC, '1' when idle
      test_o : OUT std_logic; --! test monitor of the UART, for the scope
      err_o : OUT std_logic; --! one pulse: invalid command to Registers
      sine_value_o : OUT sine_value_t; --! sine value of the sample now
      hsync_n_o : OUT std_logic; --! horizontal sync, low active
      vsync_n_o : OUT std_logic; --! vertical sync, low active
      red_o : OUT vga_red_t; --! red value of the pixel
      green_o : OUT vga_green_t; --! green value of the pixel
      blue_o : OUT vga_blue_t --! blue value of the pixel
    );
  END COMPONENT gcsg_top_e;

END PACKAGE gcsg_pkg;
