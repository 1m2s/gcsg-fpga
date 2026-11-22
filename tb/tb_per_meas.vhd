--! @file  tb_per_meas.vhd
--! @brief  Self-checking testbench of the period measurement
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;
LIBRARY work;
  USE work.gcsg_pkg.ALL;

--! @brief Testbench has no ports
ENTITY tb_per_meas_e IS
END tb_per_meas_e;

--! @brief Clock, stimulus, pulse counter and checks for per_meas_e
ARCHITECTURE tb_per_meas_a OF tb_per_meas_e IS

  CONSTANT clk_period_c : time := 8 ns; --! 125 MHz
  CONSTANT settle_c : time := 1 ns; --! wait before a check
  CONSTANT us_div_tb_c : positive := 5; --! small divider for the test
  CONSTANT timeout_tb_c : period_t := x"0000100"; --! small limit, 100 us
  CONSTANT margin_c : positive := 3; --! extra rising edges after a pulse

  SIGNAL clk_s : std_logic := '0'; --! clock
  SIGNAL rst_s : std_logic := '1'; --! reset
  SIGNAL passage_s : std_logic := '0'; --! wire for pass_i
  SIGNAL measured_period_s : period_t; --! wire for period_o
  SIGNAL valid_pulse_s : std_logic; --! wire for per_valid_o
  SIGNAL timeout_pulse_s : std_logic; --! wire for timeout_o
  SIGNAL valid_count_s : natural := 0; --! valid pulses since 0 ns
  SIGNAL timeout_count_s : natural := 0; --! timeout pulses since 0 ns
  SIGNAL sim_end_s : std_logic := '0'; --! stops the clock

BEGIN

  -- The wires are not named like period_s, per_valid_s and timeout_s:
  -- these names are signals inside the dut.

  --! @brief Puts the DUT into the tb with a small divider and limit
  dut : per_meas_e
    GENERIC MAP(
      us_div_g => us_div_tb_c,
      timeout_bcd_g => timeout_tb_c
    )
    PORT MAP(
      clk_i => clk_s,
      rst_i => rst_s,
      pass_i => passage_s,
      period_o => measured_period_s,
      per_valid_o => valid_pulse_s,
      timeout_o => timeout_pulse_s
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

  --! @brief Counts the rising edges at which a report output is read as '1'
  count_p : PROCESS(clk_s)
  BEGIN
    IF (clk_s'event AND clk_s = '1') THEN
      IF (valid_pulse_s = '1') THEN
        valid_count_s <= valid_count_s + 1;
      END IF;
      IF (timeout_pulse_s = '1') THEN
        timeout_count_s <= timeout_count_s + 1;
      END IF;
    END IF;
  END PROCESS count_p;

  --! @brief Sends the passages and checks the three outputs
  stim_p : PROCESS

    VARIABLE pass_v : integer := 0; --! passed checks
    VARIABLE fail_v : integer := 0; --! failed checks

    --! @brief One check: assertion plus counter
    PROCEDURE check (ok_i : IN boolean; msg_i : IN string) IS
    BEGIN
      ASSERT ok_i REPORT msg_i SEVERITY error;
      IF ok_i THEN
        pass_v := pass_v + 1;
      ELSE
        fail_v := fail_v + 1;
      END IF;
    END PROCEDURE check;

    --! @brief Checks the three outputs, one check per output
    PROCEDURE check_outputs (valid_i : IN std_logic;
      timeout_i : IN std_logic; period_i : IN period_t;
      msg_i : IN string) IS
    BEGIN
      check(valid_pulse_s = valid_i, msg_i & ": per_valid_o");
      check(timeout_pulse_s = timeout_i, msg_i & ": timeout_o");
      check(measured_period_s = period_i, msg_i & ": period_o");
    END PROCEDURE check_outputs;

    --! @brief Checks the three outputs after each of n_i rising edges
    PROCEDURE check_edges (n_i : IN positive; valid_i : IN std_logic;
      timeout_i : IN std_logic; period_i : IN period_t;
      msg_i : IN string) IS
    BEGIN
      FOR i IN 1 TO n_i LOOP
        WAIT UNTIL clk_s = '1';
        WAIT FOR settle_c;
        check_outputs(valid_i, timeout_i, period_i, msg_i);
      END LOOP;
    END PROCEDURE check_edges;

    --! @brief Checks the number of valid and of timeout pulses
    PROCEDURE check_counts (valid_n_i : IN natural;
      timeout_n_i : IN natural; msg_i : IN string) IS
    BEGIN
      check(valid_count_s = valid_n_i, msg_i & ": valid pulses");
      check(timeout_count_s = timeout_n_i, msg_i & ": timeout pulses");
    END PROCEDURE check_counts;

    --! @brief Waits for n_i rising edges and settle_c, without a check
    PROCEDURE wait_edges (n_i : IN positive) IS
    BEGIN
      FOR i IN 1 TO n_i LOOP
        WAIT UNTIL clk_s = '1';
      END LOOP;
      WAIT FOR settle_c;
    END PROCEDURE wait_edges;

    --! @brief Sets pass_i to '1' 2 ns after the call, for one clock period
    PROCEDURE send_passage IS
    BEGIN
      WAIT FOR clk_period_c / 4;
      passage_s <= '1', '0' AFTER clk_period_c;
    END PROCEDURE send_passage;

  BEGIN

    -- Times are for clk_period_c = 8 ns, us_div_tb_c = 5, a limit of
    -- 0000100 and margin_c = 3.
    -- Rising edges: 4, 12, 20, ... ns. pass_i changes 3 ns after one
    -- and is read at the next one, 5 ns later.
    -- N = clock periods between the rising edges that read passage 1
    -- and passage 3. Value of the first period after a start:
    -- (N - 1) / 5, of a later period: (N - 2) / 5, without remainder.
    -- A pulse is checked at the rising edge before it, at the pulse
    -- and at 1 + margin_c rising edges after it.
    -- A wait after such a check has "- margin_c", so the passages keep
    -- their rising edges when margin_c changes.
    -- The counts run from 0 ns. A reset does not clear them.
    -- Time comments: first the rising edge, then the action.

    -- T1: reset
    -- Does: reset is on from 0 ns to 23 ns. Nothing is sent.
    -- Expects: no pulse, period_o is 0000000.
    -- Why: every later test starts from this known state.
    -- Finds: no reset branch in period_p; reset on the wrong level.
    -- rising edges 4 to 20 ns, checks 5 to 21 ns
    check_edges(3, '0', '0', x"0000000", "T1: during the reset");
    WAIT FOR clk_period_c / 4; -- rising edge at 20 ns, now 23 ns
    rst_s <= '0';

    -- T2: first report
    -- Does: skip pulse read at 36 ns, a rest of 520 clock periods,
    -- then passages read at 4196, 4356 and 4644 ns (N = 56).
    -- Expects: one valid pulse after the rising edge at 4652 ns with
    -- (56 - 1) / 5 = 11, so 0000011. No other pulse.
    -- Why: this is the basic job of the block. The rest of 520 clock
    -- periods is longer than the limit (100 * 5 = 500). So a stopwatch
    -- that wrongly starts at the skip pulse gives a timeout pulse. The
    -- value 11 needs a carry from 9 to 10.
    -- Finds: BCD carry faults; no skip state; no store in copy_st.
    wait_edges(1); -- rising edge at 28 ns, now 29 ns
    send_passage; -- skip pulse: rising edge at 28 ns, '1' at 31 ns
    wait_edges(520); -- rising edge at 4188 ns, now 4189 ns
    send_passage; -- passage 1: rising edge at 4188 ns, '1' at 4191 ns
    wait_edges(20); -- rising edge at 4348 ns, now 4349 ns
    send_passage; -- passage 2: rising edge at 4348 ns, '1' at 4351 ns
    wait_edges(36); -- rising edge at 4636 ns, now 4637 ns
    send_passage; -- passage 3: rising edge at 4636 ns, '1' at 4639 ns
    -- rising edge at 4644 ns, check at 4645 ns
    check_edges(1, '0', '0', x"0000000", "T2: before the pulse");
    -- rising edge at 4652 ns, check at 4653 ns
    check_edges(1, '1', '0', x"0000011", "T2: valid pulse");
    -- rising edges 4660 to 4684 ns, checks 4661 to 4685 ns
    check_edges(1 + margin_c, '0', '0', x"0000011", "T2: after the pulse");
    check_counts(1, 0, "T2");

    -- T3: two more periods
    -- Does: only 2 new passages per period. Passage 3 of the old
    -- period is passage 1 of the new one. Passages read at 5044 and
    -- 5492 ns (N = 106), then at 5652 and 5868 ns (N = 47).
    -- Expects: valid pulse after 5500 ns with (106 - 2) / 5 = 20,
    -- remainder dropped, so 0000020. Valid pulse after 5876 ns with
    -- (47 - 2) / 5 = 9, so 0000009.
    -- Why: the pendulum swings on, so the block must measure without a
    -- gap. The stopwatch must start at 0 again each time.
    -- Finds: no clear in copy_st; clear also in valid_st; counting one
    -- clock period early.
    wait_edges(47 - margin_c); -- rising edge at 5036 ns, now 5037 ns
    send_passage; -- passage 2: rising edge at 5036 ns, '1' at 5039 ns
    wait_edges(56); -- rising edge at 5484 ns, now 5485 ns
    send_passage; -- passage 3: rising edge at 5484 ns, '1' at 5487 ns
    -- rising edge at 5492 ns, check at 5493 ns
    check_edges(1, '0', '0', x"0000011", "T3: before the pulse");
    -- rising edge at 5500 ns, check at 5501 ns
    check_edges(1, '1', '0', x"0000020", "T3: valid pulse");
    -- rising edges 5508 to 5532 ns, checks 5509 to 5533 ns
    check_edges(1 + margin_c, '0', '0', x"0000020", "T3: after the pulse");
    wait_edges(17 - margin_c); -- rising edge at 5644 ns, now 5645 ns
    send_passage; -- passage 2: rising edge at 5644 ns, '1' at 5647 ns
    wait_edges(27); -- rising edge at 5860 ns, now 5861 ns
    send_passage; -- passage 3: rising edge at 5860 ns, '1' at 5863 ns
    -- rising edge at 5868 ns, check at 5869 ns
    check_edges(1, '0', '0', x"0000020", "T3: before the pulse");
    -- rising edge at 5876 ns, check at 5877 ns
    check_edges(1, '1', '0', x"0000009", "T3: valid pulse");
    -- rising edges 5884 to 5908 ns, checks 5885 to 5909 ns
    check_edges(1 + margin_c, '0', '0', x"0000009", "T3: after the pulse");
    check_counts(3, 0, "T3");

    -- T4: reset during a measurement
    -- Does: passage read at 6028 ns, then reset on at 6087 ns, off at
    -- 6103 ns. Then skip pulse read at 6116 ns and passages read at
    -- 6356, 6556 and 6876 ns (N = 65).
    -- Expects: period_o is 0000000 at 6088 ns, before the next rising
    -- edge at 6092 ns. Later a valid pulse after 6884 ns with
    -- (65 - 1) / 5 = 12, remainder dropped, so 0000012.
    -- Why: the reset is asynchronous (it works without a rising edge).
    -- It must also forget the half-done measurement.
    -- Finds: state_p without reset; synchronous reset in period_p.
    wait_edges(17 - margin_c); -- rising edge at 6020 ns, now 6021 ns
    send_passage; -- passage 2: rising edge at 6020 ns, '1' at 6023 ns
    wait_edges(8); -- rising edge at 6084 ns, now 6085 ns
    WAIT FOR clk_period_c / 4; -- rising edge at 6084 ns, now 6087 ns
    rst_s <= '1';
    WAIT FOR settle_c; -- 6088 ns, no rising edge since the reset
    check_outputs('0', '0', x"0000000", "T4: reset not at once");
    wait_edges(2); -- rising edge at 6100 ns, now 6101 ns
    WAIT FOR clk_period_c / 4; -- rising edge at 6100 ns, now 6103 ns
    rst_s <= '0';
    wait_edges(1); -- rising edge at 6108 ns, now 6109 ns
    send_passage; -- skip pulse: rising edge at 6108 ns, '1' at 6111 ns
    wait_edges(30); -- rising edge at 6348 ns, now 6349 ns
    send_passage; -- passage 1: rising edge at 6348 ns, '1' at 6351 ns
    wait_edges(25); -- rising edge at 6548 ns, now 6549 ns
    send_passage; -- passage 2: rising edge at 6548 ns, '1' at 6551 ns
    wait_edges(40); -- rising edge at 6868 ns, now 6869 ns
    send_passage; -- passage 3: rising edge at 6868 ns, '1' at 6871 ns
    -- rising edge at 6876 ns, check at 6877 ns
    check_edges(1, '0', '0', x"0000000", "T4: before the pulse");
    -- rising edge at 6884 ns, check at 6885 ns
    check_edges(1, '1', '0', x"0000012", "T4: valid pulse");
    -- rising edges 6892 to 6916 ns, checks 6893 to 6917 ns
    check_edges(1 + margin_c, '0', '0', x"0000012", "T4: after the pulse");
    check_counts(4, 0, "T4");

    -- T5: timeout without a passage
    -- Does: nothing. Passage 1 was read at 6876 ns.
    -- Expects: a timeout pulse after the rising edge at 10900 ns, 503
    -- clock periods later. period_o stays 0000012.
    -- Why: if the pendulum stops, the block must report it and not
    -- wait forever. The old period must not be lost.
    -- Finds: bcd_count_s missing in the sensitivity list; no limit
    -- check in half_st.
    wait_edges(499 - margin_c); -- rising edge at 10884 ns, now 10885 ns
    -- rising edge at 10892 ns, check at 10893 ns
    check_edges(1, '0', '0', x"0000012", "T5: before the pulse");
    -- rising edge at 10900 ns, check at 10901 ns
    check_edges(1, '0', '1', x"0000012", "T5: timeout pulse");
    -- rising edges 10908 to 10932 ns, checks 10909 to 10933 ns
    check_edges(1 + margin_c, '0', '0', x"0000012", "T5: after the pulse");
    check_counts(4, 1, "T5");

    -- T6: new period after a timeout
    -- Does: skip pulse read at 10940 ns, then passages read at 11020,
    -- 11820 and 12708 ns (N = 211).
    -- Expects: a valid pulse after 12716 ns with (211 - 1) / 5 = 42,
    -- so 0000042.
    -- Why: after a timeout the block must start fresh, like after a
    -- reset.
    -- Finds: tout_st going to skip_st or half_st and not to wait_st.
    send_passage; -- skip pulse: rising edge at 10932 ns, '1' at 10935 ns
    wait_edges(10); -- rising edge at 11012 ns, now 11013 ns
    send_passage; -- passage 1: rising edge at 11012 ns, '1' at 11015 ns
    wait_edges(100); -- rising edge at 11812 ns, now 11813 ns
    send_passage; -- passage 2: rising edge at 11812 ns, '1' at 11815 ns
    wait_edges(111); -- rising edge at 12700 ns, now 12701 ns
    send_passage; -- passage 3: rising edge at 12700 ns, '1' at 12703 ns
    -- rising edge at 12708 ns, check at 12709 ns
    check_edges(1, '0', '0', x"0000012", "T6: before the pulse");
    -- rising edge at 12716 ns, check at 12717 ns
    check_edges(1, '1', '0', x"0000042", "T6: valid pulse");
    -- rising edges 12724 to 12748 ns, checks 12725 to 12749 ns
    check_edges(1 + margin_c, '0', '0', x"0000042", "T6: after the pulse");
    check_counts(5, 1, "T6");

    -- T7: passage 3 at the rising edge that reads the limit
    -- Does: passages read at 14708 and 16732 ns (N = 503). At the
    -- rising edge at 16732 ns the stopwatch reads 0000100 too.
    -- Expects: a timeout pulse after 16732 ns, no valid pulse.
    -- period_o stays 0000042.
    -- Why: both conditions are true at one rising edge. The design
    -- rule is: the timeout wins.
    -- Finds: passage checked before the limit in full_st; no limit
    -- check in full_st.
    wait_edges(247 - margin_c); -- rising edge at 14700 ns, now 14701 ns
    send_passage; -- passage 2: rising edge at 14700 ns, '1' at 14703 ns
    wait_edges(252); -- rising edge at 16716 ns, now 16717 ns
    -- rising edge at 16724 ns, check at 16725 ns
    check_edges(1, '0', '0', x"0000042", "T7: before the pulse");
    send_passage; -- passage 3: rising edge at 16724 ns, '1' at 16727 ns
    -- rising edge at 16732 ns, check at 16733 ns
    check_edges(1, '0', '1', x"0000042", "T7: timeout pulse");
    -- rising edges 16740 to 16764 ns, checks 16741 to 16765 ns
    check_edges(1 + margin_c, '0', '0', x"0000042", "T7: after the pulse");
    check_counts(5, 2, "T7");

    -- T8: largest valid period
    -- Does: skip pulse read at 16772 ns, then passages read at 16852,
    -- 18852 and 20860 ns (N = 501).
    -- Expects: a valid pulse after 20868 ns with (501 - 1) / 5 = 100,
    -- so 0000100, the limit itself.
    -- Why: it is the boundary test for decision A. A period equal to
    -- the limit is still valid.
    -- Finds: none of the 42 faults. It fails only if the code is
    -- changed to option B.
    send_passage; -- skip pulse: rising edge at 16764 ns, '1' at 16767 ns
    wait_edges(10); -- rising edge at 16844 ns, now 16845 ns
    send_passage; -- passage 1: rising edge at 16844 ns, '1' at 16847 ns
    wait_edges(250); -- rising edge at 18844 ns, now 18845 ns
    send_passage; -- passage 2: rising edge at 18844 ns, '1' at 18847 ns
    wait_edges(251); -- rising edge at 20852 ns, now 20853 ns
    send_passage; -- passage 3: rising edge at 20852 ns, '1' at 20855 ns
    -- rising edge at 20860 ns, check at 20861 ns
    check_edges(1, '0', '0', x"0000042", "T8: before the pulse");
    -- rising edge at 20868 ns, check at 20869 ns
    check_edges(1, '1', '0', x"0000100", "T8: valid pulse");
    -- rising edges 20876 to 20900 ns, checks 20877 to 20901 ns
    check_edges(1 + margin_c, '0', '0', x"0000100", "T8: after the pulse");
    check_counts(6, 2, "T8");

    -- T9: passage 2 at the rising edge that reads the limit
    -- Does: passage 2 is read at 24884 ns, 503 clock periods after
    -- passage 1 at 20860 ns.
    -- Expects: a timeout pulse after 24884 ns, no valid pulse.
    -- period_o stays 0000100.
    -- Why: same rule as T7, but in half_st. This state has its own IF
    -- lines, so it needs its own test.
    -- Finds: passage checked before the limit in half_st.
    wait_edges(499 - margin_c); -- rising edge at 24868 ns, now 24869 ns
    -- rising edge at 24876 ns, check at 24877 ns
    check_edges(1, '0', '0', x"0000100", "T9: before the pulse");
    send_passage; -- passage 2: rising edge at 24876 ns, '1' at 24879 ns
    -- rising edge at 24884 ns, check at 24885 ns
    check_edges(1, '0', '1', x"0000100", "T9: timeout pulse");
    -- rising edges 24892 to 24916 ns, checks 24893 to 24917 ns
    check_edges(1 + margin_c, '0', '0', x"0000100", "T9: after the pulse");
    check_counts(6, 3, "T9");

    -- Result, still at 24917 ns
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

END tb_per_meas_a;