--! @file  per_meas_a.vhd
--! @brief  Architecture of the period measurement
--! @author  M.Sellami
--------------------------------------------------------------------------

--! @brief Moore FSM that controls a stopwatch and a period register
--!
--! @dot
--! digraph per_meas_fsm {
--!   rankdir=LR;
--!   node [shape=circle, fontname="Helvetica", fontsize=10];
--!   edge [fontname="Helvetica", fontsize=9];
--!   rst [shape=point, style=invis];
--!   wait_st [shape=doublecircle,
--!            label="wait_st\nstopwatch_clear_s = '1'"];
--!   skip_st [label="skip_st\nstopwatch_clear_s = '1'"];
--!   half_st [label="half_st"];
--!   full_st [label="full_st"];
--!   copy_st [label="copy_st\nstopwatch_clear_s = '1'\nperiod_store_s = '1'"];
--!   valid_st [label="valid_st\nper_valid_s = '1'"];
--!   tout_st [label="tout_st\nstopwatch_clear_s = '1'\ntimeout_s = '1'"];
--!   rst -> wait_st [label="rst_i"];
--!   wait_st -> skip_st [label="pass_i = '1'"];
--!   skip_st -> half_st [label="pass_i = '1'"];
--!   half_st -> tout_st [label="bcd_count_s = timeout_bcd_g"];
--!   half_st -> full_st
--!     [label="bcd_count_s /= timeout_bcd_g\nand pass_i = '1'"];
--!   full_st -> tout_st [label="bcd_count_s = timeout_bcd_g"];
--!   full_st -> copy_st
--!     [label="bcd_count_s /= timeout_bcd_g\nand pass_i = '1'"];
--!   copy_st -> valid_st [label="always"];
--!   valid_st -> half_st [label="always"];
--!   tout_st -> wait_st [label="always"];
--! }
--! @enddot
ARCHITECTURE per_meas_a OF per_meas_e IS

  --! @brief States of the FSM, the first one is the reset state
  TYPE per_meas_state_t IS (
    wait_st, -- after a reset or a timeout
    skip_st, -- first pulse seen, it is not counted
    half_st, -- passage 1 seen, the stopwatch runs
    full_st, -- passage 2 seen, the stopwatch runs
    copy_st, -- passage 3 seen, the period is stored
    valid_st, -- the new period is reported
    tout_st -- the limit is reached, the timeout is reported
  );

  SIGNAL state_s : per_meas_state_t; --! state of the FSM
  SIGNAL nextstate_s : per_meas_state_t; --! state after the next rising edge
  SIGNAL stopwatch_clear_s : std_logic; --! '1' holds the stopwatch at 0
  SIGNAL period_store_s : std_logic; --! '1' loads the period register
  SIGNAL per_valid_s : std_logic; --! '1' in valid_st
  SIGNAL timeout_s : std_logic; --! '1' in tout_st
  SIGNAL us_div_count_s : integer RANGE 0 TO us_div_g - 1; --! clock periods
  SIGNAL us_tick_s : std_logic; --! microsecond tick, one clock period
  SIGNAL bcd_count_s : period_t; --! stopwatch value in microseconds, BCD
  SIGNAL period_s : period_t; --! copy of the last period

BEGIN

  ------------------------------------------------------------------------
  -- FSM block 1: next state logic
  ------------------------------------------------------------------------

  --! @brief Next state from the state, pass_i and the stopwatch value
  nextstate_p : PROCESS(state_s, pass_i, bcd_count_s)
  BEGIN
    -- no condition met: stay in the state
    nextstate_s <= state_s;
    CASE state_s IS
      WHEN wait_st =>
        -- the first pulse is not counted
        IF (pass_i = '1') THEN
          nextstate_s <= skip_st;
        END IF;
      WHEN skip_st =>
        -- passage 1: the period starts
        IF (pass_i = '1') THEN
          nextstate_s <= half_st;
        END IF;
      WHEN half_st =>
        -- the limit is checked first, so a timeout wins over a passage
        IF (bcd_count_s = timeout_bcd_g) THEN
          nextstate_s <= tout_st;
        ELSIF (pass_i = '1') THEN
          nextstate_s <= full_st;
        END IF;
      WHEN full_st =>
        IF (bcd_count_s = timeout_bcd_g) THEN
          nextstate_s <= tout_st;
        ELSIF (pass_i = '1') THEN
          nextstate_s <= copy_st;
        END IF;
      WHEN copy_st =>
        nextstate_s <= valid_st;
      WHEN valid_st =>
        -- passage 3 was also passage 1 of the next period
        nextstate_s <= half_st;
      WHEN tout_st =>
        nextstate_s <= wait_st;
    END CASE;
  END PROCESS nextstate_p;

  ------------------------------------------------------------------------
  -- FSM block 2: state register
  ------------------------------------------------------------------------

  --! @brief Clocks the state
  state_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      state_s <= wait_st;
    ELSIF (clk_i'event AND clk_i = '1') THEN
      state_s <= nextstate_s;
    END IF;
  END PROCESS state_p;

  ------------------------------------------------------------------------
  -- FSM block 3: output logic
  ------------------------------------------------------------------------

  --! @brief Outputs of the FSM, they depend on the state only (Moore)
  output_p : PROCESS(state_s)
  BEGIN
    -- defaults: the stopwatch runs, nothing is stored or reported
    stopwatch_clear_s <= '0';
    period_store_s <= '0';
    per_valid_s <= '0';
    timeout_s <= '0';
    CASE state_s IS
      WHEN wait_st =>
        stopwatch_clear_s <= '1';
      WHEN skip_st =>
        stopwatch_clear_s <= '1';
      WHEN half_st =>
        NULL;
      WHEN full_st =>
        NULL;
      WHEN copy_st =>
        -- the period is stored at the edge that clears the stopwatch
        stopwatch_clear_s <= '1';
        period_store_s <= '1';
      WHEN valid_st =>
        per_valid_s <= '1';
      WHEN tout_st =>
        stopwatch_clear_s <= '1';
        timeout_s <= '1';
    END CASE;
  END PROCESS output_p;

  ------------------------------------------------------------------------
  -- Stopwatch part 1: divider for the microsecond tick
  ------------------------------------------------------------------------

  --! @brief One microsecond tick after every us_div_g clock periods
  us_tick_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      us_div_count_s <= 0;
      us_tick_s <= '0';
    ELSIF (clk_i'event AND clk_i = '1') THEN
      IF (stopwatch_clear_s = '1') THEN
        -- the stopwatch is held at 0
        us_div_count_s <= 0;
        us_tick_s <= '0';
      ELSIF (us_div_count_s = us_div_g - 1) THEN
        -- one microsecond is over
        us_div_count_s <= 0;
        us_tick_s <= '1';
      ELSE
        us_div_count_s <= us_div_count_s + 1;
        us_tick_s <= '0';
      END IF;
    END IF;
  END PROCESS us_tick_p;

  ------------------------------------------------------------------------
  -- Stopwatch part 2: BCD counter
  ------------------------------------------------------------------------

  --! @brief Adds 1 to the BCD value at every microsecond tick
  bcd_count_p : PROCESS(clk_i, rst_i)
    VARIABLE bcd_carry_v : std_logic; --! '1': this digit must count
    --! one digit, taken out of bcd_count_s
    VARIABLE bcd_digit_v : unsigned(bcd_digit_width_c - 1 DOWNTO 0);
  BEGIN
    IF (rst_i = '1') THEN
      bcd_count_s <= (OTHERS => '0');
    ELSIF (clk_i'event AND clk_i = '1') THEN
      IF (stopwatch_clear_s = '1') THEN
        bcd_count_s <= (OTHERS => '0');
      ELSIF (us_tick_s = '1') THEN
        -- digit 0 always counts
        bcd_carry_v := '1';
        -- all digits change at the same rising edge, digit 0 first
        FOR digit_nr IN 0 TO bcd_digit_count_c - 1 LOOP
          -- take the digit with the number digit_nr out of the vector
          bcd_digit_v := unsigned(bcd_count_s(
            bcd_digit_width_c * digit_nr + bcd_digit_width_c - 1
            DOWNTO bcd_digit_width_c * digit_nr
          ));
          IF (bcd_carry_v = '1') THEN
            IF (bcd_digit_v = bcd_digit_max_c) THEN
              -- 9 goes to 0, the next digit must count too
              bcd_digit_v := (OTHERS => '0');
            ELSE
              -- the carry ends here
              bcd_digit_v := bcd_digit_v + 1;
              bcd_carry_v := '0';
            END IF;
          END IF;
          -- put the digit back into the vector
          bcd_count_s(
            bcd_digit_width_c * digit_nr + bcd_digit_width_c - 1
            DOWNTO bcd_digit_width_c * digit_nr
          ) <= std_logic_vector(bcd_digit_v);
        END LOOP;
      END IF;
    END IF;
  END PROCESS bcd_count_p;

  ------------------------------------------------------------------------
  -- Period register
  ------------------------------------------------------------------------

  --! @brief Keeps the last period for the other blocks
  period_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      period_s <= (OTHERS => '0');
    ELSIF (clk_i'event AND clk_i = '1') THEN
      IF (period_store_s = '1') THEN
        period_s <= bcd_count_s;
      END IF;
    END IF;
  END PROCESS period_p;

  ------------------------------------------------------------------------
  -- output processing
  ------------------------------------------------------------------------

  period_o <= period_s;
  per_valid_o <= per_valid_s;
  timeout_o <= timeout_s;

END per_meas_a;