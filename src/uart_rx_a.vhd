--! @file  uart_rx_a.vhd
--! @brief  Architecture of the UART receiver
--! @author  M.Sellami
--------------------------------------------------------------------------

--! @brief Synchronizer, Moore FSM, two counters and a shift register
--!
--! @dot
--! digraph uart_rx_fsm {
--!   rankdir=LR;
--!   node [shape=circle, fontname="Helvetica", fontsize=10];
--!   edge [fontname="Helvetica", fontsize=9];
--!   rst [shape=point, style=invis];
--!   idle_st [shape=doublecircle,
--!            label="idle_st\ncounters_hold_s = '1'"];
--!   start_st [label="start_st"];
--!   data_st [label="data_st\nbyte_shift_s = '1'"];
--!   stop_st [label="stop_st"];
--!   valid_st [label="valid_st\ncounters_hold_s = '1'\nbyte_valid_s = '1'"];
--!   rst -> idle_st [label="rst_i"];
--!   idle_st -> start_st [label="falling_edge_s = '1'"];
--!   start_st -> data_st
--!     [label="bit_time_over_s = '1' and\nsync_ff_2_s = '0'"];
--!   start_st -> idle_st
--!     [label="bit_time_over_s = '1' and\nsync_ff_2_s /= '0'"];
--!   data_st -> stop_st
--!     [label="bit_time_over_s = '1' and\n" +
--!            "data_bit_count_s = uart_data_bits_c - 1"];
--!   stop_st -> valid_st
--!     [label="bit_time_over_s = '1' and\nsync_ff_2_s = '1'"];
--!   stop_st -> idle_st
--!     [label="bit_time_over_s = '1' and\nsync_ff_2_s /= '1'"];
--!   valid_st -> idle_st [label="always"];
--! }
--! @enddot
ARCHITECTURE uart_rx_a OF uart_rx_e IS

  --! @brief States of the FSM, the first one is the reset state
  TYPE uart_rx_state_t IS (
    idle_st, -- no frame runs, waits for a falling edge of the line
    start_st, -- falling edge was seen. FSM waits for the middle of start bit
    data_st, -- reads the 8 data bits, each in its middle
    stop_st, -- waits for the middle of the stop bit
    valid_st -- the stop bit was '1', the pulse is given
  );

  SIGNAL sync_ff_1_s : std_logic; --! first flip-flop, can be metastable
  SIGNAL sync_ff_2_s : std_logic; --! second flip-flop, the line to read
  SIGNAL line_prev_s : std_logic; --! sync_ff_2_s one clock period earlier
  SIGNAL falling_edge_s : std_logic; --! '1': the line went from '1' to '0'
  SIGNAL state_s : uart_rx_state_t; --! state of the FSM, 3FF (5states=>3bits)
  SIGNAL nextstate_s : uart_rx_state_t; --! state after the next rising edge
  SIGNAL counters_hold_s : std_logic; --! '1' holds both counters
  SIGNAL byte_shift_s : std_logic; --! '1' lets the register take a bit
  SIGNAL byte_valid_s : std_logic; --! '1' in valid_st
  --
  --! baud ticks counted in the running bit, it waits at the half, 4FF(0to15)
  SIGNAL baud_tick_count_s : integer RANGE 0 TO baud_ticks_per_bit_c - 1;
  SIGNAL bit_time_over_s : std_logic; --! '1' in the middle of a bit
  --
  --! number of the data bit that is read next 3FF(0to7) 
  SIGNAL data_bit_count_s : integer RANGE 0 TO uart_data_bits_c - 1;
  SIGNAL shift_register_s : uart_byte_t; --! the byte, bit 0 came first 8FF
  SIGNAL rx_valid_s : std_logic; --! the pulse, from a flip-flop

BEGIN

  ------------------------------------------------------------------------
  -- Synchronizer and falling edge
  ------------------------------------------------------------------------

  --! @brief Two flip-flops for the asynchronous line, a third for the edge
  sync_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      -- an idle line is '1'
      sync_ff_1_s <= '1';
      sync_ff_2_s <= '1';
      line_prev_s <= '1';
    ELSIF (clk_i'event AND clk_i = '1') THEN
      sync_ff_1_s <= rx_line_i; --FF1 takes the pin
      sync_ff_2_s <= sync_ff_1_s; --FF2 takes the old value of the first
      line_prev_s <= sync_ff_2_s; --FF3 takes the old value of the second
    END IF;
  END PROCESS sync_p;

  -- the line is '0' now and was '1' one clock period earlier
  -- the statment is concurrent and stands outside the process and 
  -- is always active
  falling_edge_s <= '1' WHEN (sync_ff_2_s = '0' AND
    line_prev_s = '1') ELSE '0';

  ------------------------------------------------------------------------
  -- FSM block 1: next state logic
  ------------------------------------------------------------------------

  --! @brief Next state from the state, the line and the two counters
  nextstate_p : PROCESS(state_s, falling_edge_s, bit_time_over_s,
    sync_ff_2_s, data_bit_count_s)
  BEGIN
    -- no condition met: stay in the state
    nextstate_s <= state_s;
    CASE state_s IS
      WHEN idle_st =>
        -- a frame begins with a falling edge
        IF (falling_edge_s = '1') THEN
          nextstate_s <= start_st;
        END IF;
      WHEN start_st =>
        IF (bit_time_over_s = '1') THEN --when we are at the middle
          IF (sync_ff_2_s = '0') THEN
            nextstate_s <= data_st;
          ELSE
            -- the line is '1' again, it was only a glitch
            nextstate_s <= idle_st;
          END IF;
        END IF;
      WHEN data_st =>
        -- the last data bit is read, the stop bit follows
        IF (bit_time_over_s = '1' AND
            data_bit_count_s = uart_data_bits_c - 1) THEN -- =7
          nextstate_s <= stop_st;
        END IF;
      WHEN stop_st =>
        IF (bit_time_over_s = '1') THEN
          IF (sync_ff_2_s = '1') THEN
            nextstate_s <= valid_st;
          ELSE
            -- wrong stop bit, the byte is not given out
            nextstate_s <= idle_st;
          END IF;
        END IF;
      WHEN valid_st =>
        -- one clock period
        nextstate_s <= idle_st;
    END CASE;
  END PROCESS nextstate_p;

  ------------------------------------------------------------------------
  -- FSM block 2: state register
  ------------------------------------------------------------------------

  --! @brief Clocks the state
  state_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      state_s <= idle_st; -- after the reset the block waits for a falling edge
    ELSIF (clk_i'event AND clk_i = '1') THEN
      state_s <= nextstate_s;
    END IF;
  END PROCESS state_p;

  ------------------------------------------------------------------------
  -- FSM block 3: output logic
  ------------------------------------------------------------------------
  -- turns the state into 3 control signals
  --! @brief Outputs of the FSM, they depend on the state only (Moore)
  output_p : PROCESS(state_s)
  BEGIN
    -- every signal has a value in every state so no latch
    -- defaults: the counters run, the register holds, no pulse
    counters_hold_s <= '0';
    byte_shift_s <= '0';
    byte_valid_s <= '0';
    CASE state_s IS
      WHEN idle_st =>
        counters_hold_s <= '1';
      WHEN start_st =>
        NULL;
      WHEN data_st =>
        byte_shift_s <= '1';
      WHEN stop_st =>
        NULL;
      WHEN valid_st =>
        counters_hold_s <= '1';
        byte_valid_s <= '1';
    END CASE;
  END PROCESS output_p;

  ------------------------------------------------------------------------
  -- Bit time: baud tick counter
  ------------------------------------------------------------------------

  --! @brief Counts the baud ticks to the middle of the running bit
  baud_tick_count_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      baud_tick_count_s <= baud_ticks_half_bit_c;
    ELSIF (clk_i'event AND clk_i = '1') THEN
      IF (counters_hold_s = '1') THEN
        -- no frame runs, the counter waits at half a bit
        baud_tick_count_s <= baud_ticks_half_bit_c;
      ELSIF (bit_time_over_s = '1') THEN
        -- the middle of a bit, 16 baud ticks to the next middle
        baud_tick_count_s <= 0;
      ELSIF (baud_tick_i = '1') THEN
        baud_tick_count_s <= baud_tick_count_s + 1;
      END IF;
    END IF;
  END PROCESS baud_tick_count_p;

  -- the first time 8 baud ticks after the falling edge, then every 16
  bit_time_over_s <= '1' WHEN (baud_tick_i = '1' AND
    baud_tick_count_s = baud_ticks_per_bit_c - 1) ELSE '0';

  ------------------------------------------------------------------------
  -- Data bit counter
  ------------------------------------------------------------------------

  --! @brief Counts the data bits that are read, 0 to 7
  data_bit_count_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      data_bit_count_s <= 0;
    ELSIF (clk_i'event AND clk_i = '1') THEN
      IF (counters_hold_s = '1') THEN
        data_bit_count_s <= 0;
      ELSIF (byte_shift_s = '1' AND bit_time_over_s = '1') THEN
        IF (data_bit_count_s = uart_data_bits_c - 1) THEN
          -- the last data bit is read
          data_bit_count_s <= 0;
        ELSE
          data_bit_count_s <= data_bit_count_s + 1;
        END IF;
      END IF;
    END IF;
  END PROCESS data_bit_count_p;

  ------------------------------------------------------------------------
  -- Shift register
  ------------------------------------------------------------------------

  --! @brief Takes one data bit in the middle of each data bit
  shift_register_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      shift_register_s <= (OTHERS => '0');
    ELSIF (clk_i'event AND clk_i = '1') THEN
      IF (byte_shift_s = '1' AND bit_time_over_s = '1') THEN
        -- shift right, the new bit comes in from the left
        shift_register_s <= sync_ff_2_s &
          shift_register_s(uart_data_bits_c - 1 DOWNTO 1);
      END IF;
    END IF;
  END PROCESS shift_register_p;

  ------------------------------------------------------------------------
  -- Valid flip-flop
  ------------------------------------------------------------------------

  --! @brief Valid flip-flop, '1' for one clock period after valid_st
  rx_valid_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      rx_valid_s <= '0';
    ELSIF (clk_i'event AND clk_i = '1') THEN
      rx_valid_s <= byte_valid_s;
    END IF;
  END PROCESS rx_valid_p;

  ------------------------------------------------------------------------
  -- output processing
  ------------------------------------------------------------------------

  rx_data_o <= shift_register_s;
  rx_valid_o <= rx_valid_s;

END uart_rx_a;