--! @file  tb_sine_gen.vhd
--! @brief  Self-checking testbench of the sine generator
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;
  USE ieee.numeric_std.ALL;
  USE ieee.math_real.ALL;
LIBRARY work;
  USE work.gcsg_pkg.ALL;

--! @brief Testbench has no ports
ENTITY tb_sine_gen_e IS
END tb_sine_gen_e;

--! @brief Clock, stimulus, change counter and checks for sine_gen_e
ARCHITECTURE tb_sine_gen_a OF tb_sine_gen_e IS

  CONSTANT clk_period_c : time := 8 ns; --! 125 MHz
  CONSTANT settle_c : time := 1 ns; --! wait before a check
  --
  --! expected clock periods of one sample at 1 kHz
  CONSTANT sample_div_1khz_tb_c : positive := 3906;
  --! expected clock periods of one sample at 2 kHz
  CONSTANT sample_div_2khz_tb_c : positive := 1953;
  CONSTANT sine_samples_tb_c : positive := 32; --! samples in one period
  CONSTANT sine_middle_tb_c : real := 128.0; --! middle of the sine
  CONSTANT sine_peak_tb_c : real := 127.0; --! peak of the sine
  CONSTANT margin_c : positive := 3; --! extra rising edges after an event

  --! @brief Expected value of sample sample_i from a numerical sine:
  --! round(128 + 127 * sin(2 * pi * sample_i / 32)) at full amplitude
  --! (half_i = '0'), this value divided by 2 and rounded down at half
  --! amplitude (half_i = '1')
  FUNCTION expected_sine_f (sample_i : IN natural; half_i : IN std_logic)
    RETURN sine_value_t IS
    VARIABLE value_v : natural; --! the expected value as a number
  BEGIN
    value_v := natural(round(sine_middle_tb_c + sine_peak_tb_c
      * sin(math_2_pi * real(sample_i) / real(sine_samples_tb_c))));
    IF (half_i = '1') THEN
      value_v := value_v / 2;
    END IF;
    RETURN std_logic_vector(to_unsigned(value_v, sine_width_c));
  END FUNCTION expected_sine_f;

  SIGNAL clk_s : std_logic := '0'; --! clock
  SIGNAL rst_s : std_logic := '1'; --! reset
  SIGNAL frequency_bit_s : std_logic := '0'; --! wire for frequency_select_i
  SIGNAL amplitude_bit_s : std_logic := '0'; --! wire for amplitude_select_i
  SIGNAL sample_value_s : sine_value_t; --! wire for sine_value_o
  --
  --! sine_value_o as it was read at the rising edge before, it starts
  --! with the reset value (sample 0, full)
  SIGNAL value_prev_s : sine_value_t := expected_sine_f(0, '0');
  SIGNAL change_count_s : natural := 0; --! changes of sine_value_o since 0 ns
  SIGNAL sim_end_s : std_logic := '0'; --! stops the clock

BEGIN

  -- The wires are not named like signals inside the dut: sine_value_s,
  -- sine_full_s, sample_tick_s and sample_count_s are names in sine_gen.

  --! @brief Puts the DUT into the tb, it has no generics
  dut : sine_gen_e
    PORT MAP(
      clk_i => clk_s,
      rst_i => rst_s,
      frequency_select_i => frequency_bit_s,
      amplitude_select_i => amplitude_bit_s,
      sine_value_o => sample_value_s
    );

  --! @brief Clock until sim_end_s is set, then stop
  clk_p : PROCESS
  BEGIN
    WHILE (sim_end_s = '0') LOOP
      clk_s <= '0';
      WAIT FOR clk_period_c / 2;
      clk_s <= '1';
      WAIT FOR clk_period_c / 2;
    END LOOP;
    WAIT;
  END PROCESS clk_p;

  --! @brief Counts the rising edges at which sine_value_o is read with
  --! another value than at the rising edge before
  count_p : PROCESS(clk_s)
  BEGIN
    IF (clk_s'event AND clk_s = '1') THEN
      IF (sample_value_s /= value_prev_s) THEN
        change_count_s <= change_count_s + 1;
      END IF;
      value_prev_s <= sample_value_s;
    END IF;
  END PROCESS count_p;

  --! @brief Sets the two bits and the reset and checks the sine values
  stim_p : PROCESS

    VARIABLE pass_v : integer := 0; --! passed checks
    VARIABLE fail_v : integer := 0; --! failed checks

    --! One check: assertion plus counter
    PROCEDURE check (ok_i : IN boolean; msg_i : IN string) IS
    BEGIN
      ASSERT ok_i REPORT msg_i SEVERITY error;
      IF ok_i THEN
        pass_v := pass_v + 1;
      ELSE
        fail_v := fail_v + 1;
      END IF;
    END PROCEDURE check;

    --! @brief Checks sine_value_o now: the value of sample_i, full
    --! (half_i = '0') or half (half_i = '1')
    PROCEDURE check_value (sample_i : IN natural; half_i : IN std_logic;
      msg_i : IN string) IS
    BEGIN
      check(sample_value_s = expected_sine_f(sample_i, half_i),
            msg_i & ": sine_value_o");
    END PROCEDURE check_value;

    --! @brief Does this check after each of n_i rising edges
    PROCEDURE check_edges (n_i : IN positive; sample_i : IN natural;
      half_i : IN std_logic; msg_i : IN string) IS
    BEGIN
      FOR i IN 1 TO n_i LOOP
        WAIT UNTIL clk_s = '1';
        WAIT FOR settle_c;
        check_value(sample_i, half_i, msg_i);
      END LOOP;
    END PROCEDURE check_edges;

    --! @brief Checks the number of changes since 0 ns
    PROCEDURE check_count (count_i : IN natural; msg_i : IN string) IS
    BEGIN
      check(change_count_s = count_i, msg_i & ": changes");
    END PROCEDURE check_count;

    --! @brief Waits for n_i rising edges and settle_c, without a check
    PROCEDURE wait_edges (n_i : IN positive) IS
    BEGIN
      FOR i IN 1 TO n_i LOOP
        WAIT UNTIL clk_s = '1';
      END LOOP;
      WAIT FOR settle_c;
    END PROCEDURE wait_edges;

    --! @brief The testbench stands after the rising edge x, sample_i is
    --! shown. The next sample is expected after the rising edge
    --! x + length_i. Checks sample_i at the rising edge before it and the
    --! next sample at it. Two checks.
    PROCEDURE check_step (length_i : IN positive; sample_i : IN natural;
      half_i : IN std_logic; msg_i : IN string) IS
    BEGIN
      wait_edges(length_i - 2);
      check_edges(1, sample_i, half_i, msg_i & ": before the step");
      check_edges(1, (sample_i + 1) MOD sine_samples_tb_c, half_i,
                  msg_i & ": step");
    END PROCEDURE check_step;

    --! @brief Plays reg_file: changes frequency_select_i and
    --! amplitude_select_i together, 2 ns after the call (3 ns after an
    --! edge)
    PROCEDURE set_select (frequency_i : IN std_logic;
      amplitude_i : IN std_logic) IS
    BEGIN
      WAIT FOR clk_period_c / 4;
      frequency_bit_s <= frequency_i;
      amplitude_bit_s <= amplitude_i;
    END PROCEDURE set_select;

  BEGIN

    -- Times are for clk_period_c = 8 ns and margin_c = 3.
    -- Rising edges: 4, 12, 20, ... ns. A check is 1 ns after its edge.
    -- set_select plays reg_file: a bit changes 3 ns after a rising edge.
    -- The times are real, the dut has no generics. A sample takes 3906
    -- clock periods at 1 kHz and 1953 at 2 kHz, a period of 32 samples
    -- 124992 or 62496 clock periods.
    -- E = the rising edge at which the down counter of the dut is 0. The
    -- dut reads the frequency bit there and loads the divider for the
    -- next sample. That sample is shown after E + 1.
    -- "Sample k after x": sine_value_o shows sample k from the rising
    -- edge x on.
    -- check_step checks a step at two rising edges: the last one of the
    -- old sample and the first one of the new sample. A sample that is
    -- one clock period too short or too long fails there.
    -- The expected values come from expected_sine_f, a numerical sine,
    -- not from the package. At full amplitude they are the rounded
    -- values, at most half a step off the sine (SG01 allows one step).
    -- At half amplitude they are these values divided by 2, rounded down
    -- (SG6).
    -- The amplitude bit acts at once. Its check is 1 ns after the
    -- change, with no rising edge in between.
    -- count_p compares sine_value_o at every rising edge with the rising
    -- edge before and counts the changes. A change after the rising edge
    -- x is counted at x + 8 ns. The count runs from 0 ns, a reset does
    -- not clear it. It guards the rising edges that have no check.
    -- Time comments: first the rising edge, then the action.

    -- T1: reset
    -- Does: reset is on from 0 ns to 23 ns. Both bits are '0'.
    -- Expects: sample 0 at full amplitude, x"80", at the rising edges 4,
    -- 12 and 20 ns.
    -- Why: every later test starts from this known state. An output that
    -- is not driven is 'U' here.
    -- Finds: sine_value_o not driven; the sample counter reset to 1; the
    -- amplitude bit inverted; the ELSE of amplitude_p or sine_full_s in
    -- its sensitivity list missing; a wrong sample 0 in the package.
    -- rising edges 4 to 20 ns, checks 5 to 21 ns
    check_edges(3, 0, '0', "T1: during the reset");
    WAIT FOR clk_period_c / 4; -- rising edge at 20 ns, now 23 ns
    rst_s <= '0';

    -- T2: one period at 1 kHz and full amplitude after the reset
    -- Does: nothing. Both bits stay '0'.
    -- Expects: sample 1 after 31276 ns, the 3907th rising edge after the
    -- reset. Then every 3906 clock periods the next sample, against the
    -- numerical sine. After sample 31, at 999964 ns, comes sample 0.
    -- 31 changes counted.
    -- Why: the basic job of the block (SG01, SG02) and the wrap from 31
    -- to 0 (SG05). The down counter starts at the 1 kHz divider - 1 at
    -- the reset, so sample 0 lasts one clock period more (SG8). Every
    -- value of the table is checked once at full amplitude; the length
    -- of a 1 kHz sample is checked in T3, T5 and T6.
    -- Finds: a wrong value or two values swapped in the table; the wrap
    -- after 30 or to 1; the count reset to 0 or to the 2 kHz divider;
    -- the 1 kHz divider one off; the dividers swapped; the sample tick
    -- never set or never cleared; the sample counter counting without
    -- it or twice.
    -- rising edge at 31268 ns, check at 31269 ns: sample 0
    -- rising edge at 31276 ns, check at 31277 ns: sample 1
    check_step(sample_div_1khz_tb_c + 1, 0, '0', "T2: sample 0");
    FOR i IN 2 TO sine_samples_tb_c LOOP
      -- rising edges 62524 to 999964 ns: samples 2 to 31, then 0
      wait_edges(sample_div_1khz_tb_c - 1);
      check_edges(1, i MOD sine_samples_tb_c, '0',
                  "T2: sample " & integer'image(i MOD sine_samples_tb_c));
    END LOOP;
    check_count(31, "T2"); -- still 999965 ns

    -- T3: amplitude bit to half in a sample
    -- Does: amplitude bit '1' at 1007967 ns, 1000 clock periods after
    -- the step to sample 0 at 999964 ns.
    -- Expects: sample 0 at half amplitude, x"40", at once. Sample 1 at
    -- half amplitude, x"4C", after 1031212 ns, 3906 clock periods after
    -- 999964 ns. 33 changes counted.
    -- Why: the amplitude bit is used at once (SG7), so the value changes
    -- without a rising edge, and the timing goes on. Only the amplitude
    -- bit changes, so the two bits cannot be swapped (SG03, SG06).
    -- Finds: half around 128, a shift by two bits or to the left, a '1'
    -- shifted in; bit 7 not assigned at half; the amplitude bit through
    -- a flip-flop, taken at a sample tick, or missing in the sensitivity
    -- list of amplitude_p; the frequency bit used as the amplitude bit.
    wait_edges(1000); -- rising edge at 1007964 ns, now 1007965 ns
    set_select('0', '1'); -- rising edge at 1007964 ns, change at 1007967 ns
    WAIT FOR settle_c; -- 1007968 ns, no rising edge since the change
    check_value(0, '1', "T3: half at once");
    -- rising edge at 1031204 ns, check at 1031205 ns: sample 0
    -- rising edge at 1031212 ns, check at 1031213 ns: sample 1
    check_step(sample_div_1khz_tb_c - 1000, 0, '1', "T3");
    check_count(33, "T3");

    -- T4: frequency bit to 2 kHz in a sample
    -- Does: frequency bit '1' at 1039215 ns, 1000 clock periods after
    -- the step to sample 1 at 1031212 ns.
    -- Expects: sample 1 keeps its old length, sample 2 after 1062460 ns,
    -- 3906 clock periods after 1031212 ns. Sample 2 is a 2 kHz sample,
    -- sample 3 after 1078084 ns, 1953 clock periods later. 35 changes
    -- counted.
    -- Why: the frequency bit is read only when the down counter is 0
    -- (SG7), so a running sample is never cut. Only the frequency bit
    -- changes (SG02, SG06).
    -- Finds: the frequency bit used at once (a running sample is cut),
    -- read only at the reset, or never giving 2 kHz; the 2 kHz divider
    -- one off.
    wait_edges(1000); -- rising edge at 1039212 ns, now 1039213 ns
    set_select('1', '1'); -- rising edge at 1039212 ns, change at 1039215 ns
    -- rising edge at 1062452 ns, check at 1062453 ns: sample 1
    -- rising edge at 1062460 ns, check at 1062461 ns: sample 2
    check_step(sample_div_1khz_tb_c - 1000, 1, '1', "T4: sample 1");
    -- rising edge at 1078076 ns, check at 1078077 ns: sample 2
    -- rising edge at 1078084 ns, check at 1078085 ns: sample 3
    check_step(sample_div_2khz_tb_c, 2, '1', "T4: sample 2");
    check_count(35, "T4");

    -- T5: both bits back in the clock period before E
    -- Does: both bits '0' at 1093695 ns, 3 ns after the rising edge
    -- 1093692 ns. E = 1093700 ns reads them.
    -- Expects: sample 3 at full amplitude, x"C7", at E. Sample 4 after
    -- 1093708 ns: sample 3 had 1953 clock periods. Sample 4 is a 1 kHz
    -- sample: sample 5 after 1124956 ns, 3906 clock periods later. 38
    -- changes counted.
    -- Why: a boundary value (V03): the last clock period in which the
    -- frequency bit still counts for the next sample. Two events in one
    -- clock period (V13): the amplitude changes the running sample, the
    -- frequency only the next one.
    -- Finds: the frequency bit through a flip-flop, or stored one rising
    -- edge before E.
    -- rising edge at 1093692 ns, now 1093693 ns
    wait_edges(sample_div_2khz_tb_c - 2);
    set_select('0', '0'); -- rising edge at 1093692 ns, change at 1093695 ns
    -- rising edge at 1093700 ns (E), check at 1093701 ns
    check_edges(1, 3, '0', "T5: before the step");
    -- rising edge at 1093708 ns, check at 1093709 ns
    check_edges(1, 4, '0', "T5: step");
    -- rising edge at 1124948 ns, check at 1124949 ns: sample 4
    -- rising edge at 1124956 ns, check at 1124957 ns: sample 5
    check_step(sample_div_1khz_tb_c, 4, '0', "T5: sample 4");
    check_count(38, "T5");

    -- T6: reset at E
    -- Does: E = 1156196 ns. Reset on at 1156197 ns, off at 1156199 ns:
    -- 2 ns, with no edge of the clock in between. Both bits '1' at
    -- 1156197 ns, together with the reset.
    -- Expects: sample 0 at half amplitude, x"40", at 1156198 ns, at once.
    -- No step at the rising edges 1156204 to 1156228 ns. Sample 1 after
    -- 1187452 ns, the 3907th rising edge after the reset, at 2 kHz too.
    -- Sample 2 after 1203076 ns, 1953 clock periods later. 41 changes
    -- counted.
    -- Why: the reset is asynchronous, so the counters must take it
    -- without an edge of the clock. It comes in the clock period after
    -- E, while the sample tick is '1': the sample counter must not step.
    -- The down counter starts at the 1 kHz divider - 1 (SG8), and the
    -- frequency bit is read at the first E after the reset.
    -- Finds: no reset branch, a synchronous reset or rst_i not in the
    -- sensitivity list, for sample_count_p; a synchronous reset or rst_i
    -- not in the sensitivity list for sample_tick_p, or the sample tick
    -- not reset; the first sample after a reset always at 1 kHz.
    -- rising edge at 1156196 ns (E), now 1156197 ns
    wait_edges(sample_div_1khz_tb_c - 1);
    rst_s <= '1';
    frequency_bit_s <= '1';
    amplitude_bit_s <= '1';
    WAIT FOR settle_c; -- 1156198 ns, no rising edge since the reset
    check_value(0, '1', "T6: reset at once");
    WAIT FOR settle_c; -- 1156199 ns, 1 ns before the falling edge
    rst_s <= '0';
    -- rising edges 1156204 to 1156228 ns, checks 1156205 to 1156229 ns
    check_edges(1 + margin_c, 0, '1', "T6: after the reset");
    -- rising edge at 1187444 ns, check at 1187445 ns: sample 0
    -- rising edge at 1187452 ns, check at 1187453 ns: sample 1
    check_step(sample_div_1khz_tb_c + 1 - (1 + margin_c), 0, '1',
               "T6: sample 0");
    -- rising edge at 1203068 ns, check at 1203069 ns: sample 1
    -- rising edge at 1203076 ns, check at 1203077 ns: sample 2
    check_step(sample_div_2khz_tb_c, 1, '1', "T6: sample 1");
    check_count(41, "T6");

    -- Result, still at 1203077 ns
    IF (fail_v = 0) THEN
      REPORT "Everything is fine: " & integer'image(pass_v)
             & " checks passed" SEVERITY note;
    ELSE
      REPORT integer'image(fail_v) & " of "
             & integer'image(pass_v + fail_v)
             & " checks failed" SEVERITY error;
    END IF;

    -- Stop the clock, the simulation then ends by itself
    sim_end_s <= '1';
    WAIT;
  END PROCESS stim_p;

END tb_sine_gen_a;