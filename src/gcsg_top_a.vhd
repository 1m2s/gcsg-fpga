
--only places the blocks and draws wires between them

ARCHITECTURE gcsg_top_a OF gcsg_top_e IS

  --signals

  --in words: the PC sends a command on the line, the UART turns it into bytes, 
  -- and the registers block answers through the UART.
  -- The DataPath puts the pendulum period into the registers

  --comes from rst_sync goes to reset of all blocks
  SIGNAL rst_sync_s : std_logic; --reset after synchronizer

  --comes from datapath period_o goes to registers ro_regs_i places 1 to 4
  SIGNAL period_s : period_t; --32-bit BCD period from the DataPath, period_t comes from gcsg_pkg

  --these 2 signals carry the receive direction, PC to Registers
    --comes from UART ascii_o goes to registers rx_data_i
  SIGNAL uart_rx_byte_s : uart_byte_t; --byte received
    --comes from UART rx_ready_o goes to registers rx_valid_i
  SIGNAL uart_rx_ready_s : std_logic; --one clock period pulse that says byte is new

  --these 3 signals carry the send direction, Regs to PC
    --comes from registers tx_data_o goes to UART ascii_i
  SIGNAL uart_tx_byte_s : uart_byte_t; --reply charachter
    --comes from registers tx_start_o goes to UART start_tx_i
  SIGNAL uart_tx_start_s : std_logic; --pulse that says send it 
    --comes from UART tx_ready_o goes to registers tx_busy_i
  SIGNAL uart_tx_ready_s : std_logic; --uart's pulse after the stop bit

BEGIN

--place block with a label and connect connect each port left is port , right is signal

  rst_sync : rst_sync_e
    PORT MAP(
      clk_i => clk_i,
      rst_i => rst_i,
      rst_o => rst_sync_s
    );

  datapath : datapath_top
    PORT MAP(
      clk_i => clk_i,
      rst_i => rst_sync_s,
      sensor_i => sensor_i,
      period_o => period_s,
      --regs see 0x9 to 0xc see running count not finished period so reading a period may be courrpt
      latch_o => OPEN -- no block that take it , so period is saved anywhere 
    );

  uart_top_br : uart_top_br_e
    PORT MAP(
      clk_i => clk_i,
      rst_i => rst_sync_s,
      rx_i => rx_i,
      tx_o => tx_o,
      start_tx_i => uart_tx_start_s, --the registers "send it" pulse starts the tramistter
      reg_bit_i => baud_select_9600_c, --baud fixed because no register bit drives it yet
      rx_ready_o => uart_rx_ready_s, --a new byte was received
      tx_ready_o => uart_tx_ready_s, --a byte was sent
      test_o => test_o, 
      ascii_i => uart_tx_byte_s, --byte to send comes from the registers
      ascii_o => uart_rx_byte_s --the received byte goes to the registers
    );

  regblock : regblock_e
    PORT MAP(
      clk_i => clk_i,
      rst_i => rst_sync_s,
      rx_data_i => uart_rx_byte_s, --pass received byte
      rx_valid_i => uart_rx_ready_s, --new byte pulse
      tx_busy_i => uart_tx_ready_s, --the uarts done pulse goes to busy input works beacuse fsm waits for 1
      tx_data_o => uart_tx_byte_s, --send the reply character
      tx_start_o => uart_tx_start_s, --start pulse of the uart
      ro_regs_i(ro_place_status_c) => ro_value_none_c, --status 0x8 gets 00 because no block gives status bits
      ro_regs_i(ro_place_period_byte_0_c) => 
        period_s(period_byte_0_range_t), --address 0x9 gets bit 7 to 0 of the period 
      ro_regs_i(ro_place_period_byte_1_c) =>
        period_s(period_byte_1_range_t), --15 to 8
      ro_regs_i(ro_place_period_byte_2_c) =>
        period_s(period_byte_2_range_t), --23 to 16
      ro_regs_i(ro_place_period_byte_3_c) =>
        period_s(period_byte_3_range_t), --31 to 24 
      ro_regs_i(ro_place_sine_sample_c) => ro_value_none_c, --no sine generator block
      ro_regs_i(ro_place_reserved_e_c) => ro_value_none_c, --unused
      ro_regs_i(ro_place_reserved_f_c) => ro_value_none_c, --unused
      rw_regs_o => OPEN, --the 8 setting the pc writes (0x0 to 0x7) go nowhere so pc can write and write but nothing in hardware uses them
      err_o => err_o --error pulse for invalid command 
    );
END gcsg_top_a;
