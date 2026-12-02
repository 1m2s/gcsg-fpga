--! @file  gcsg_top_a.vhd
--! @brief  Architecture of the top level
--! @author  M.Sellami
--------------------------------------------------------------------------

--! @brief Structure only: the ten blocks and the wires between them
ARCHITECTURE gcsg_top_a OF gcsg_top_e IS

  SIGNAL rst_sync_s : std_logic; --! synchronized reset of all other blocks
  SIGNAL pass_s : std_logic; --! one pulse per passage
  SIGNAL period_s : period_t; --! last period in microseconds, BCD
  SIGNAL per_valid_s : std_logic; --! one pulse: period_s is new
  SIGNAL timeout_s : std_logic; --! one pulse: no period within the limit
  SIGNAL rx_data_s : uart_byte_t; --! received byte
  SIGNAL rx_valid_s : std_logic; --! one pulse: rx_data_s is new
  SIGNAL tx_data_s : uart_byte_t; --! byte to send
  SIGNAL tx_start_s : std_logic; --! one pulse: send tx_data_s
  SIGNAL tx_done_s : std_logic; --! one pulse: the byte is sent
  SIGNAL reg_addr_s : reg_addr_t; --! address of the register
  SIGNAL reg_write_data_s : reg_data_t; --! value to write
  SIGNAL reg_write_enable_s : std_logic; --! one pulse: write the register
  SIGNAL reg_read_data_s : reg_data_t; --! content of the register
  SIGNAL reg_addr_ok_s : std_logic; --! '1': a register is at reg_addr_s
  SIGNAL reg_writable_s : std_logic; --! '1': that register can be written
  SIGNAL reply_request_s : std_logic; --! '1' until reply_ack_s: a reply waits
  SIGNAL reply_write_s : std_logic; --! '1' = reply to a write, '0' = a read
  SIGNAL reply_addr_s : reg_addr_t; --! address for the reply
  SIGNAL reply_data_s : reg_data_t; --! value for the reply
  SIGNAL reply_error_s : error_code_t; --! error code, 0 = no error
  SIGNAL reply_ack_s : std_logic; --! one pulse: the reply is sent
  SIGNAL baud_select_s : std_logic; --! '0' = 9600 baud, '1' = 19200 baud
  SIGNAL frequency_select_s : std_logic; --! '0' = 1 kHz, '1' = 2 kHz
  SIGNAL amplitude_select_s : std_logic; --! '0' = full, '1' = half
  SIGNAL black_s : std_logic; --! '1': the pixel now is not visible
  SIGNAL line_count_s : vga_line_count_t; --! line now in the frame
  SIGNAL pixel_count_s : vga_pixel_count_t; --! pixel now in the line

BEGIN

  ------------------------------------------------------------------------
  -- Reset synchronizer
  ------------------------------------------------------------------------

  --! @brief The button resets at once, the release comes at a rising edge
  rst_sync : rst_sync_e
    PORT MAP(
      clk_i => clk_i,
      rst_i => rst_i,
      rst_o => rst_sync_s
    );

  ------------------------------------------------------------------------
  -- Sensor input
  ------------------------------------------------------------------------

  --! @brief Light gate: synchronized, debounced, one pulse per passage
  sens_in : sens_in_e
    GENERIC MAP(
      deb_cycles_g => deb_cycles_g
    )
    PORT MAP(
      clk_i => clk_i,
      rst_i => rst_sync_s,
      sens_i => sens_i,
      pass_o => pass_s
    );

  ------------------------------------------------------------------------
  -- Period measurement
  ------------------------------------------------------------------------

  --! @brief Pendulum period in microseconds, or a timeout
  per_meas : per_meas_e
    GENERIC MAP(
      us_div_g => us_div_g,
      timeout_bcd_g => timeout_bcd_g
    )
    PORT MAP(
      clk_i => clk_i,
      rst_i => rst_sync_s,
      pass_i => pass_s,
      period_o => period_s,
      per_valid_o => per_valid_s,
      timeout_o => timeout_s
    );

  ------------------------------------------------------------------------
  -- UART
  ------------------------------------------------------------------------

  --! @brief Baud generator, receiver and transmitter, the rate from CTRL
  uart_top : uart_top_e
    PORT MAP(
      clk_i => clk_i,
      rst_i => rst_sync_s,
      baud_select_i => baud_select_s,
      rx_line_i => rx_line_i,
      tx_data_i => tx_data_s,
      tx_start_i => tx_start_s,
      rx_data_o => rx_data_s,
      rx_valid_o => rx_valid_s,
      tx_line_o => tx_line_o,
      tx_done_o => tx_done_s,
      baud_tick_o => baud_tick_o
    );

  ------------------------------------------------------------------------
  -- Command decoder
  ------------------------------------------------------------------------

  --! @brief Takes the commands from the PC, writes or reads a register
  cmd_dec : cmd_dec_e
    PORT MAP(
      clk_i => clk_i,
      rst_i => rst_sync_s,
      rx_data_i => rx_data_s,
      rx_valid_i => rx_valid_s,
      reg_read_data_i => reg_read_data_s,
      reg_addr_ok_i => reg_addr_ok_s,
      reg_writable_i => reg_writable_s,
      reply_ack_i => reply_ack_s,
      reg_addr_o => reg_addr_s,
      reg_write_data_o => reg_write_data_s,
      reg_write_enable_o => reg_write_enable_s,
      reply_request_o => reply_request_s,
      reply_write_o => reply_write_s,
      reply_addr_o => reply_addr_s,
      reply_data_o => reply_data_s,
      reply_error_o => reply_error_s
    );

  ------------------------------------------------------------------------
  -- Register file
  ------------------------------------------------------------------------

  --! @brief ID and CTRL, the bits of CTRL go to the UART, sine and image
  reg_file : reg_file_e
    PORT MAP(
      clk_i => clk_i,
      rst_i => rst_sync_s,
      addr_i => reg_addr_s,
      write_data_i => reg_write_data_s,
      write_enable_i => reg_write_enable_s,
      read_data_o => reg_read_data_s,
      addr_ok_o => reg_addr_ok_s,
      writable_o => reg_writable_s,
      -- no message S yet, so the stream bit has no reader
      stream_enable_o => OPEN,
      baud_select_o => baud_select_s,
      frequency_select_o => frequency_select_s,
      amplitude_select_o => amplitude_select_s
    );

  ------------------------------------------------------------------------
  -- TX sequencer
  ------------------------------------------------------------------------

  --! @brief Sends the reply, the timeout T and the period P to the PC
  tx_seq : tx_seq_e
    PORT MAP(
      clk_i => clk_i,
      rst_i => rst_sync_s,
      period_i => period_s,
      per_valid_i => per_valid_s,
      timeout_i => timeout_s,
      reply_request_i => reply_request_s,
      reply_write_i => reply_write_s,
      reply_addr_i => reply_addr_s,
      reply_data_i => reply_data_s,
      reply_error_i => reply_error_s,
      tx_done_i => tx_done_s,
      reply_ack_o => reply_ack_s,
      tx_data_o => tx_data_s,
      tx_start_o => tx_start_s
    );

  ------------------------------------------------------------------------
  -- Sine generator
  ------------------------------------------------------------------------

  --! @brief The sine values go straight to the pins
  sine_gen : sine_gen_e
    PORT MAP(
      clk_i => clk_i,
      rst_i => rst_sync_s,
      frequency_select_i => frequency_select_s,
      amplitude_select_i => amplitude_select_s,
      sine_value_o => sine_value_o
    );

  ------------------------------------------------------------------------
  -- VGA timing
  ------------------------------------------------------------------------

  --! @brief Sync pulses to the pins, the counts to the image block
  vga_sync : vga_sync_e
    PORT MAP(
      clk_i => clk_i,
      rst_i => rst_sync_s,
      hsync_n_o => hsync_n_o,
      vsync_n_o => vsync_n_o,
      black_o => black_s,
      line_count_o => line_count_s,
      pixel_count_o => pixel_count_s
    );

  ------------------------------------------------------------------------
  -- VGA image
  ------------------------------------------------------------------------

  --! @brief Draws the sine table with the same two bits as the sine
  vga_image : vga_image_e
    PORT MAP(
      clk_i => clk_i,
      rst_i => rst_sync_s,
      line_count_i => line_count_s,
      pixel_count_i => pixel_count_s,
      black_i => black_s,
      frequency_select_i => frequency_select_s,
      amplitude_select_i => amplitude_select_s,
      red_o => red_o,
      green_o => green_o,
      blue_o => blue_o
    );

END gcsg_top_a;