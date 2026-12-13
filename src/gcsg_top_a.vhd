--! @file  gcsg_top_a.vhd
--! @brief  Architecture of the group top level
--! @author  M.Sellami
--------------------------------------------------------------------------

--! @brief Structure only: the delivered blocks and the wires between them
ARCHITECTURE gcsg_top_a OF gcsg_top_e IS

  SIGNAL rst_sync_s : std_logic; --! synchronized reset of all other blocks
  --
  SIGNAL period_s : period_t; --! period of the DataPath for the Registers
  --
  SIGNAL uart_rx_byte_s : uart_byte_t; --! received byte for the Registers
  SIGNAL uart_rx_ready_s : std_logic; --! one pulse: uart_rx_byte_s is new
  SIGNAL uart_tx_byte_s : uart_byte_t; --! reply byte of the Registers
  SIGNAL uart_tx_start_s : std_logic; --! one pulse: send uart_tx_byte_s
  SIGNAL uart_tx_ready_s : std_logic; --! one pulse: the byte is sent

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
      period_o => period_s,
      -- no block yet that keeps this pulse for the STATUS register
      latch_o => OPEN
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
      -- no register for the baud rate yet, so the rate stays at 9600 baud
      reg_bit_i => baud_select_9600_c,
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
      -- no block yet that gives the two status bits
      ro_regs_i(ro_place_status_c) => ro_value_none_c,
      ro_regs_i(ro_place_period_byte_0_c) =>
        period_s(period_byte_0_range_t),
      ro_regs_i(ro_place_period_byte_1_c) =>
        period_s(period_byte_1_range_t),
      ro_regs_i(ro_place_period_byte_2_c) =>
        period_s(period_byte_2_range_t),
      ro_regs_i(ro_place_period_byte_3_c) =>
        period_s(period_byte_3_range_t),
      -- no SineGen block yet that gives the sine sample
      ro_regs_i(ro_place_sine_sample_c) => ro_value_none_c,
      ro_regs_i(ro_place_reserved_e_c) => ro_value_none_c,
      ro_regs_i(ro_place_reserved_f_c) => ro_value_none_c,
      -- no SineGen block yet that reads the registers
      rw_regs_o => OPEN,
      err_o => err_o
    );

END gcsg_top_a;
