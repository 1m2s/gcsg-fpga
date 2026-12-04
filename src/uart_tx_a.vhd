--! @file  uart_tx_a.vhd
--! @brief  Architecture of the UART transmitter
--! @author  M.Sellami
--------------------------------------------------------------------------

--! @brief Moore FSM that controls two counters, a shift register and the line
--!
--! @dot
--! digraph uart_tx_fsm {
--!   rankdir=LR;
--!   node [shape=circle, fontname="Helvetica", fontsize=10];
--!   edge [fontname="Helvetica", fontsize=9];
--!   rst [shape=point, style=invis];
--!   idle_st [shape=doublecircle,
--!            label="idle_st\ncounters_clear_s = '1'\nbyte_load_s = '1'"];
--!   start_st [label="start_st\nline_start_s = '1'"];
--!   data_st [label="data_st\nbyte_shift_s = '1'\nline_data_s = '1'"];
--!   stop_st [label="stop_st"];
--!   done_st [label="done_st\ncounters_clear_s = '1'\ntx_done_s = '1'"];
--!   rst -> idle_st [label="rst_i"];
--!   idle_st -> start_st [label="tx_start_i = '1'"];
--!   start_st -> data_st [label="bit_time_over_s = '1'"];
--!   data_st -> stop_st
--!     [label="bit_time_over_s = '1' and\n" +
--!            "data_bit_count_s = uart_data_bits_c - 1"];
--!   stop_st -> done_st [label="bit_time_over_s = '1'"];
--!   done_st -> idle_st [label="always"];
--! }
--! @enddot
ARCHITECTURE uart_tx_a OF uart_tx_e IS

  --the type stands here as this is the only arch that uses it
  --! @brief States of the FSM, the first one is the reset state
  TYPE uart_tx_state_t IS (
    idle_st, -- no frame runs, the line is '1'
    start_st, -- the start bit is sent
    data_st, -- the 8 data bits are sent
    stop_st, -- the stop bit is sent
    done_st -- the byte is sent, the pulse is given
  );
  -- NOTE(me):
  --idle last: until a start, its the reset state
  --start last: 16 baud ticks
  --data last: 8x16 baud ticks
  --stop last: 16 baud ticks
  --done last: one clock period

  -- NOTE(me):the state
  SIGNAL state_s : uart_tx_state_t; --! state of the FSM
  -- NOTE(me): driven by state_p and its 3 flipflops due to the 5 states
  SIGNAL nextstate_s : uart_tx_state_t; --! state after the next rising edge
  -- NOTE(me): driven by nextstate_p and it has no flip flop as its
  -- combinational logic
  -- NOTE(me): 6 Moore outputs, all come from output_p and none has a Flip-Flop

  -- NOTE(me): the six moore outputs
  SIGNAL counters_clear_s : std_logic; --! '1' holds both counters at 0
  -- NOTE(me):1 in idle_st,done_st
  SIGNAL byte_load_s : std_logic; --! '1' copies tx_data_i into the register
  -- NOTE(me):1 in idle_st
  SIGNAL byte_shift_s : std_logic; --! '1' lets the register shift
  -- NOTE(me):1 in data_st
  SIGNAL line_start_s : std_logic; --! '1': the line takes the start bit(0)
  -- NOTE(me):1 in start_st
  SIGNAL line_data_s : std_logic; --! '1': the line takes bit 0 of the register
  -- NOTE(me):1 in data_st
  SIGNAL tx_done_s : std_logic; --! '1' in done_st

  -- NOTE(me): the data path
  --! baud ticks counted in the running bit
  SIGNAL baud_tick_count_s : integer RANGE 0 TO baud_ticks_per_bit_c - 1;
  -- NOTE(me): 0 to 15 , 4 Flip-Flops
  SIGNAL bit_time_over_s : std_logic; --! '1' at the 16th baud tick of a bit
  -- NOTE(me):no flipflop as its logic
  --! number of the data bit on the line
  SIGNAL data_bit_count_s : integer RANGE 0 TO uart_data_bits_c - 1;
  -- NOTE(me):0 to 7 , 3 Flip-Flops
  SIGNAL shift_register_s : uart_byte_t; --! the byte, bit 0 is sent next
  -- NOTE(me): uart_byte_t = std_logic_vector(7 DOWNTO 0) , 8 Flip-Flops
  SIGNAL tx_line_s : std_logic; --! the line, from 1 flip-flop

BEGIN

  ------------------------------------------------------------------------
  -- FSM block 1: next state logic
  ------------------------------------------------------------------------

  -- NOTE(me): answers one question all the time: "which state comes after the
  -- next rising edge?" this process is the arrows on your fsm diagram written
  -- as code it reads the state now and 3 inputs and it puts the answer on
  -- nextstate_s , it has no clock so it stores nothing state_p copies the
  -- answer at each rising edge
  --! @brief Next state from the state, the start and the two counters
  nextstate_p : PROCESS(state_s, tx_start_i, bit_time_over_s, data_bit_count_s)
  -- NOTE(me):
  BEGIN
    -- no condition met: stay in the state
    nextstate_s <= state_s; --next state is this state now
    -- NOTE(me): inside a process the last assignment that runs wins so if an
    -- if below is true its assignment replaces this one if not this one stays
    CASE state_s IS
    -- NOTE(me): picks one branch by the state now
      WHEN idle_st =>
        -- a start is read only here
        IF (tx_start_i = '1') THEN
          nextstate_s <= start_st;
        -- NOTE(me): in a IF, = compare , <= assigns
        END IF;
      WHEN start_st =>
        IF (bit_time_over_s = '1') THEN
          nextstate_s <= data_st;
        END IF;
      WHEN data_st =>
        -- the last data bit is over, the stop bit follows
        IF (bit_time_over_s = '1' AND
            data_bit_count_s = uart_data_bits_c - 1) THEN
          nextstate_s <= stop_st;
        END IF;
      WHEN stop_st =>
        IF (bit_time_over_s = '1') THEN
          nextstate_s <= done_st;
        END IF;
      WHEN done_st =>
        -- one clock period, a start is not read here
        nextstate_s <= idle_st;
    END CASE;
  END PROCESS nextstate_p;

  -- NOTE(me): state_s is one clock period behind nextstate_s. nextstate_s is
  -- only one delta cycle behind state_s, and that costs no time.

  ------------------------------------------------------------------------
  -- FSM block 2: state register
  ------------------------------------------------------------------------
  -- NOTE(me):these are the 3FF of the state, at every rising edge they copy
  -- nextstate_s
  --! @brief Clocks the state
  state_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      state_s <= idle_st;
    ELSIF (clk_i'event AND clk_i = '1') THEN
      state_s <= nextstate_s;
    END IF;
  END PROCESS state_p;

  ------------------------------------------------------------------------
  -- FSM block 3: output logic
  ------------------------------------------------------------------------

  -- NOTE(me):this process turns the state into six control signals for the data
  -- path
  --! @brief Outputs of the FSM, they depend on the state only (Moore)
  output_p : PROCESS(state_s)
  BEGIN
    -- defaults: the counters run, the register holds, the line takes '1'
    counters_clear_s <= '0';
    byte_load_s <= '0';
    byte_shift_s <= '0';
    line_start_s <= '0';
    line_data_s <= '0';
    tx_done_s <= '0';
    CASE state_s IS
      WHEN idle_st =>
        counters_clear_s <= '1';
        byte_load_s <= '1';
      -- NOTE(me): counter held at 0, register copies the input
      WHEN start_st =>
        line_start_s <= '1';
      -- NOTE(me): the line take 0(the startbit)
      WHEN data_st =>
        byte_shift_s <= '1';
        line_data_s <= '1';
      -- NOTE(me): the register may shift and the line takes bit 0
      WHEN stop_st =>
        NULL;
      -- NOTE(me): null means do nothing so all six signals stay 0 so the line
      -- takes 1
      WHEN done_st =>
        counters_clear_s <= '1';
        tx_done_s <= '1';
      -- NOTE(me): the counter held at 0, pulse '1'
    END CASE;
  END PROCESS output_p;

  ------------------------------------------------------------------------
  -- Bit time: baud tick counter
  ------------------------------------------------------------------------

  --! @brief Counts the baud ticks of the running bit, 0 to 15
  baud_tick_count_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      baud_tick_count_s <= 0;
    ELSIF (clk_i'event AND clk_i = '1') THEN
      IF (counters_clear_s = '1') THEN
        -- no frame runs, the counter is held at 0
        baud_tick_count_s <= 0;
      ELSIF (bit_time_over_s = '1') THEN
        -- the 16th baud tick, the next bit starts at 0
        baud_tick_count_s <= 0;
      ELSIF (baud_tick_i = '1') THEN
        baud_tick_count_s <= baud_tick_count_s + 1;
        -- NOTE(me): increment the baud tick counter
      END IF;
    END IF;
  END PROCESS baud_tick_count_p;

  -- conditional signal assignment it basically says the bit is over at the 16th
  -- baud tick
  -- NOTE(me):bit_time_over_s is 1 when baud_tick_i = 1 and baud_tick_count_s =
  -- 16-1=15 else its 0
  bit_time_over_s <= '1' WHEN (baud_tick_i = '1' AND
    baud_tick_count_s = baud_ticks_per_bit_c - 1) ELSE '0';

  ------------------------------------------------------------------------
  -- Data bit counter
  ------------------------------------------------------------------------
  -- NOTE(me): data_st is one state for 8 bits this counter holds the number of
  -- data bits that is on the line 0 to 7
  --! @brief Counts the data bits that are sent, 0 to 7
  data_bit_count_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      data_bit_count_s <= 0;
    ELSIF (clk_i'event AND clk_i = '1') THEN
      IF (counters_clear_s = '1') THEN
        data_bit_count_s <= 0; -- it may be in idle or done
      ELSIF (byte_shift_s = '1' AND bit_time_over_s = '1') THEN
        IF (data_bit_count_s = uart_data_bits_c - 1) THEN
          -- NOTE(me):the count = 7 then go back to 0 because range ends at 7
          -- the last data bit is over
          data_bit_count_s <= 0;
        ELSE
          data_bit_count_s <= data_bit_count_s + 1; -- NOTE(me):increment
        END IF;
      END IF;
    END IF;
  END PROCESS data_bit_count_p;

  ------------------------------------------------------------------------
  -- Shift register
  ------------------------------------------------------------------------
  -- NOTE(me): after each data bit it shifts right by one so the next bit stands
  -- at bit 0
  --! @brief Holds the byte, bit 0 is the next data bit for the line
  shift_register_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      shift_register_s <= (OTHERS => '0'); -- resets all 8 bits to 0
    ELSIF (clk_i'event AND clk_i = '1') THEN
      IF (byte_load_s = '1') THEN
        -- idle: the register copies the byte input(tx_data_i) in every clock
        -- period
        shift_register_s <= tx_data_i;
      ELSIF (byte_shift_s = '1' AND bit_time_over_s = '1') THEN
        -- shift right, a '0' comes in from the left
        shift_register_s <= '0' &
          shift_register_s(uart_data_bits_c - 1 DOWNTO 1);
        -- NOTE(me): & joins 0 to the upper 7 bits , 8 shifts per frame
      END IF;
    END IF;
  END PROCESS shift_register_p;

  ------------------------------------------------------------------------
  -- Line flip-flop
  ------------------------------------------------------------------------
  -- NOTE(me):this is the one flipflop that drives the line
  -- the line is one clock period behind the state due to the Flip-Flop
  --! @brief Line flip-flop, the state says which value it takes
  tx_line_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      tx_line_s <= '1'; -- NOTE(me): because an idle line is '1'
    ELSIF (clk_i'event AND clk_i = '1') THEN
      IF (line_start_s = '1') THEN
        tx_line_s <= '0'; -- NOTE(me): at a start bit line take 0
      ELSIF (line_data_s = '1') THEN
        tx_line_s <= shift_register_s(0);
        -- NOTE(me): at the data_st the line take bit0
      ELSE
        tx_line_s <= '1'; -- NOTE(me): at idle, stop and done the line take 1
      END IF;
    END IF;
  END PROCESS tx_line_p;

  ------------------------------------------------------------------------
  -- output processing
  ------------------------------------------------------------------------

  tx_line_o <= tx_line_s; -- NOTE(me): a wire from the line flipflop to the port
  tx_done_o <= tx_done_s;
  -- NOTE(me):a wire from output_p to the port, the pulse has no flip flop of
  -- its own

END uart_tx_a;