--! @file  gcsg_top_a.vhd
--! @brief  Architecture of the integrated group design
--! @author  M.Sellami
--------------------------------------------------------------------------

--! @brief Structure only: the eight blocks and the wires between them
ARCHITECTURE gcsg_top_a OF gcsg_top_e IS

  SIGNAL rst_sync_s : std_logic; --! synchronized reset of all other blocks
  --
  SIGNAL period_count_s : period_t; --! running count of the DataPath
  SIGNAL period_latch_s : std_logic; --! one pulse: the count is a period
  SIGNAL period_s : period_t; --! last whole period, for the Registers
  SIGNAL status_s : register_byte_t; --! value of the register STATUS
  --
  SIGNAL uart_rx_byte_s : uart_byte_t; --! received byte for the Registers
  SIGNAL uart_rx_ready_s : std_logic; --! one pulse: uart_rx_byte_s is new
  SIGNAL uart_tx_byte_s : uart_byte_t; --! reply byte of the Registers
  SIGNAL uart_tx_start_s : std_logic; --! one pulse: send uart_tx_byte_s
  SIGNAL uart_tx_ready_s : std_logic; --! one pulse: the byte is sent
  --
  --! the read/write registers, CTRL goes to the UART, sine and image
  SIGNAL register_values_s : register_values_t;
  --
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
  -- DataPath (block of A. Karki)
  ------------------------------------------------------------------------

  --! @brief Light gate to the pendulum period in microseconds, BCD
  datapath : datapath_top
    PORT MAP(
      clk_i => clk_i,
      rst_i => rst_sync_s,
      sensor_i => sensor_i,
      period_o => period_count_s,
      latch_o => period_latch_s
    );

  ------------------------------------------------------------------------
  -- Period hold
  ------------------------------------------------------------------------

  --! @brief Keeps the count of the latch pulse until the next period
  per_hold : per_hold_e
    PORT MAP(
      clk_i => clk_i,
      rst_i => rst_sync_s,
      period_i => period_count_s,
      latch_i => period_latch_s,
      period_o => period_s,
      status_o => status_s
    );

  ------------------------------------------------------------------------
  -- UART (block of P. Princejot)
  ------------------------------------------------------------------------

  --! @brief Receiver, transmitter and their baud rate counters
  uart_top_br : uart_top_br_e
    PORT MAP(
      clk_i => clk_i,
      rst_i => rst_sync_s,
      rx_i => rx_i,
      tx_o => tx_o,
      start_tx_i => uart_tx_start_s,
      reg_bit_i =>
        register_values_s(register_place_ctrl_c)(ctrl_baud_bit_c),
      rx_ready_o => uart_rx_ready_s,
      tx_ready_o => uart_tx_ready_s,
      test_o => test_o,
      ascii_i => uart_tx_byte_s,
      ascii_o => uart_rx_byte_s
    );

  ------------------------------------------------------------------------
  -- Registers (block of S. Puthur Jose)
  ------------------------------------------------------------------------

  --! @brief Commands from the UART write and read the registers
  regblock : regblock_e
    PORT MAP(
      clk_i => clk_i,
      rst_i => rst_sync_s,
      rx_data_i => uart_rx_byte_s,
      rx_valid_i => uart_rx_ready_s,
      -- the UART has no busy output, its pulse at the end of a byte is
      -- the only signal of the transmitter
      tx_busy_i => uart_tx_ready_s,
      tx_data_o => uart_tx_byte_s,
      tx_start_o => uart_tx_start_s,
      ro_regs_i(ro_place_status_c) => status_s,
      ro_regs_i(ro_place_period_byte_0_c) =>
        period_s(period_byte_0_range_t),
      ro_regs_i(ro_place_period_byte_1_c) =>
        period_s(period_byte_1_range_t),
      ro_regs_i(ro_place_period_byte_2_c) =>
        period_s(period_byte_2_range_t),
      ro_regs_i(ro_place_period_byte_3_c) =>
        period_s(period_byte_3_range_t),
      -- sine_value_o is an output of the top level, so it cannot be
      -- read here: the register of the sine sample stays 0
      ro_regs_i(ro_place_sine_sample_c) => ro_value_none_c,
      ro_regs_i(ro_place_reserved_e_c) => ro_value_none_c,
      ro_regs_i(ro_place_reserved_f_c) => ro_value_none_c,
      rw_regs_o => register_values_s,
      err_o => err_o
    );

  ------------------------------------------------------------------------
  -- Sine generator
  ------------------------------------------------------------------------

  --! @brief The sine values go straight to the pins
  sine_gen : sine_gen_e
    PORT MAP(
      clk_i => clk_i,
      rst_i => rst_sync_s,
      frequency_select_i =>
        register_values_s(register_place_ctrl_c)(ctrl_frequency_bit_c),
      amplitude_select_i =>
        register_values_s(register_place_ctrl_c)(ctrl_amplitude_bit_c),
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
      frequency_select_i =>
        register_values_s(register_place_ctrl_c)(ctrl_frequency_bit_c),
      amplitude_select_i =>
        register_values_s(register_place_ctrl_c)(ctrl_amplitude_bit_c),
      red_o => red_o,
      green_o => green_o,
      blue_o => blue_o
    );

END gcsg_top_a;
