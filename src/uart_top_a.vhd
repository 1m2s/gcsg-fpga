--! @file  uart_top_a.vhd
--! @brief  Architecture of the UART block
--! @author  M.Sellami
--------------------------------------------------------------------------

--! @brief Structure only: one baud generator, the receiver, the transmitter
ARCHITECTURE uart_top_a OF uart_top_e IS

  --! baud tick, from the baud generator to receiver and transmitter
  SIGNAL baud_tick_s : std_logic; -- to carry baud tick signal,a wire is needed


BEGIN

  ------------------------------------------------------------------------
  -- Baud generator
  ------------------------------------------------------------------------
  --bit timing
  --! @brief One baud generator, so both directions have the same baud rate
  baud_gen : baud_gen_e
    PORT MAP(
      clk_i => clk_i,
      rst_i => rst_i,
      baud_select_i => baud_select_i, --bit that chooses speed 0is9600 1is19200
      baud_tick_o => baud_tick_s --copy of the baud tick on a port
    );

  ------------------------------------------------------------------------
  -- Receiver
  ------------------------------------------------------------------------
  --pc to fpga
  --! @brief Receiver: from the line to a byte with a valid pulse
  uart_rx : uart_rx_e
    PORT MAP(
      clk_i => clk_i,
      rst_i => rst_i,
      baud_tick_i => baud_tick_s,
      rx_line_i => rx_line_i, -- serial line from PC
      rx_data_o => rx_data_o, -- the received byte, 8 wires.
      rx_valid_o => rx_valid_o -- 1cp pulse,says the byte on rx_data)o is ready
    );

  ------------------------------------------------------------------------
  -- Transmitter
  ------------------------------------------------------------------------
  --fpga to pc
  --! @brief Transmitter: from a byte with a start pulse to the line
  uart_tx : uart_tx_e
    PORT MAP(
      clk_i => clk_i,
      rst_i => rst_i,
      baud_tick_i => baud_tick_s,
      tx_data_i => tx_data_i, -- the byte to send, 8 wires
      tx_start_i => tx_start_i, --pulse that says send the byte on tx_data now
      tx_line_o => tx_line_o, --serial line ot the pc, 1 wire
      tx_done_o => tx_done_o -- 1cp pulse, says the byte is sent, give next
    );

  ------------------------------------------------------------------------
  -- output processing
  ------------------------------------------------------------------------

  baud_tick_o <= baud_tick_s; -- copy of the baud tick on a port, oscilloscope

END uart_top_a;