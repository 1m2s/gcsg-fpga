--! @file  gcsg_top_a.vhd
--! @brief  Architecture of the group top level
--! @author  M.Sellami
--------------------------------------------------------------------------

--! @brief Structure only: the delivered blocks and the wires between them
ARCHITECTURE gcsg_top_a OF gcsg_top_e IS

  SIGNAL rst_sync_s : std_logic; --! synchronized reset of all other blocks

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
      -- no block yet that sends the period to the UART byte by byte
      period_o => OPEN,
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
      -- no block yet that gives the bytes of the period and their start
      start_tx_i => tx_start_none_c,
      -- no Registers block yet, so the rate stays at 9600 baud
      reg_bit_i => baud_select_9600_c,
      -- no Registers block yet that reads the received byte
      rx_ready_o => OPEN,
      -- no block yet that waits for the end of a byte
      tx_ready_o => OPEN,
      test_o => test_o,
      ascii_i => tx_byte_none_c,
      ascii_o => OPEN
    );

END gcsg_top_a;
