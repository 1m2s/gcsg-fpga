--! @file  tb_baud_gen.vhd
--! @brief  Self-checking testbench of the baud generator
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;
LIBRARY work;
  USE work.gcsg_pkg.ALL;

--! @brief Testbench has no ports
ENTITY tb_baud_gen_e IS
END tb_baud_gen_e;

--! @brief Clock, stimulus, pulse counter and checks for baud_gen_e
ARCHITECTURE tb_baud_gen_a OF tb_baud_gen_e IS

  CONSTANT clk_period_c : time := 8 ns; --! 125 MHz
  CONSTANT settle_c : time := 1 ns; --! wait before a check
  --! expected clock periods between two baud ticks at 9600 baud
  CONSTANT baud_div_9600_tb_c : positive := 814;
  --! expected clock periods between two baud ticks at 19200 baud
  CONSTANT baud_div_19200_tb_c : positive := 407;
  CONSTANT margin_c : positive := 3; --! extra rising edges after a pulse

  SIGNAL clk_s : std_logic := '0'; --! clock
  SIGNAL rst_s : std_logic := '1'; --! reset
  SIGNAL rate_select_s : std_logic := '0'; --! wire for baud_select_i
  SIGNAL baud_pulse_s : std_logic; --! wire for baud_tick_o
  SIGNAL baud_pulse_count_s : natural := 0; --! baud ticks since 0 ns
  SIGNAL sim_end_s : std_logic := '0'; --! stops the clock

BEGIN

  -- The wire of the output is not named baud_tick_s: this name is a
  -- signal inside the dut.

  --! @brief Puts the DUT into the tb, it has no generics
  dut : baud_gen_e
    PORT MAP(
      clk_i => clk_s,
      rst_i => rst_s,
      baud_select_i => rate_select_s,
      baud_tick_o => baud_pulse_s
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

  --! @brief Counts the rising edges at which the baud tick is read as '1'
  count_p : PROCESS(clk_s)
  BEGIN
    IF (clk_s'event AND clk_s = '1') THEN
      IF (baud_pulse_s = '1') THEN
        baud_pulse_count_s <= baud_pulse_count_s + 1;
      END IF;
    END IF;
  END PROCESS count_p;

  --! @brief Sets the selection and the reset and checks the baud tick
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

    --! @brief Checks baud_tick_o after each of n_i rising edges
    PROCEDURE check_edges (n_i : IN positive; pulse_i : IN std_logic;
      msg_i : IN string) IS
    BEGIN
      FOR i IN 1 TO n_i LOOP
        WAIT UNTIL clk_s = '1';
        WAIT FOR settle_c;
        check(baud_pulse_s = pulse_i, msg_i);
      END LOOP;
    END PROCEDURE check_edges;

    --! @brief Checks the number of baud ticks since 0 ns
    PROCEDURE check_count (count_i : IN natural; msg_i : IN string) IS
    BEGIN
      check(baud_pulse_count_s = count_i, msg_i & ": baud ticks");
    END PROCEDURE check_count;

    --! @brief Waits for n_i rising edges and settle_c, without a check
    PROCEDURE wait_edges (n_i : IN positive) IS
    BEGIN
      FOR i IN 1 TO n_i LOOP
        WAIT UNTIL clk_s = '1';
      END LOOP;
      WAIT FOR settle_c;
    END PROCEDURE wait_edges;

    --! @brief Changes baud_select_i 2 ns after the call (3 ns after an edge)
    PROCEDURE set_select (val_i : IN std_logic) IS
    BEGIN
      WAIT FOR clk_period_c / 4;
      rate_select_s <= val_i;
    END PROCEDURE set_select;

  BEGIN

    -- Times are for clk_period_c = 8 ns and margin_c = 3.
    -- Rising edges: 4, 12, 20, ... ns. A check is 1 ns after its edge.
    -- "Baud tick after the rising edge at x": baud_tick_o is '1' from
    -- this edge to the next one.
    -- A baud tick is checked at the rising edge before it, at the baud
    -- tick and at 1 + margin_c rising edges after it.
    -- After such a check the testbench stands 1 + margin_c rising edges
    -- after the baud tick. The next two checks wait for 2 rising edges.
    -- So the wait to the next baud tick is the distance - 3 - margin_c.
    -- The long stretches between two baud ticks are not checked edge
    -- by edge. A baud tick at a wrong place is found by the count.
    -- The count runs from 0 ns. A reset does not clear it.
    -- Time comments: first the rising edge, then the action.

    -- T1: reset
    -- Does: reset is on from 0 ns to 23 ns. Selection '0'.
    -- Expects: no baud tick at the rising edges 4, 12 and 20 ns.
    -- Why: every later test starts from this known state. It also
    -- shows the reset is high active.
    -- Finds: reset on rst_i = '0'; no baud tick line in the reset
    -- branch.
    -- rising edges 4 to 20 ns, checks 5 to 21 ns
    check_edges(3, '0', "T1: during the reset");
    WAIT FOR clk_period_c / 4; -- rising edge at 20 ns, now 23 ns
    rst_s <= '0';

    -- T2: first baud tick after the reset
    -- Does: nothing. The reset went off at 23 ns.
    -- Expects: a baud tick after the first rising edge, at 28 ns. Then
    -- '0' at the rising edges 36 to 60 ns. Count 1.
    -- Why: decisions D6 and D10. The count is 0 at the reset, so the
    -- dut gives a baud tick at the first rising edge and reads the
    -- selection there. It has no reset rate of its own. The test also
    -- shows the baud tick is one clock period wide (D8).
    -- Finds: count reset to 813; no baud_tick_s <= '1'; baud tick not
    -- cleared; baud tick values swapped.
    -- rising edge at 28 ns, check at 29 ns
    check_edges(1, '1', "T2: baud tick");
    -- rising edges 36 to 60 ns, checks 37 to 61 ns
    check_edges(1 + margin_c, '0', "T2: after the baud tick");
    check_count(1, "T2");

    -- T3: 9600 baud
    -- Does: nothing. The selection stays '0'.
    -- Expects: a baud tick after the rising edge at
    -- 28 + 814 * 8 = 6540 ns. Count 2.
    -- Why: this is the basic job of the block. It is the specification
    -- row tb_baudGen: distance 814 clock periods (D4, D10).
    -- Finds: package 813 or 815. Only by the count: selection compared
    -- with '0'; 19200 loaded in both branches.
    -- Why only the count finds those two: 814 = 2 * 407. A block at
    -- 19200 has a baud tick at 6540 ns too, and one more at 3284 ns
    -- where no check looks. The count is 3, expected 2.
    -- rising edge at 6524 ns, now 6525 ns
    wait_edges(baud_div_9600_tb_c - 3 - margin_c);
    -- rising edge at 6532 ns, check at 6533 ns
    check_edges(1, '0', "T3: before the baud tick");
    -- rising edge at 6540 ns, check at 6541 ns
    check_edges(1, '1', "T3: baud tick");
    -- rising edges 6548 to 6572 ns, checks 6549 to 6573 ns
    check_edges(1 + margin_c, '0', "T3: after the baud tick");
    check_count(2, "T3");

    -- T4: selection changes to 19200 in the middle of a count
    -- Does: selection '1' at 10551 ns. That is 501 clock periods after
    -- the baud tick at 6540 ns.
    -- Expects: the running count is finished. Baud tick after
    -- 6540 + 814 * 8 = 13052 ns, none before it. Count 3.
    -- Why: decision D6, option C. A new selection is used only at a
    -- baud tick, so there is no unspecified distance.
    -- Finds: selection used at once (up counter with >=).
    wait_edges(500 - margin_c); -- rising edge at 10548 ns, now 10549 ns
    set_select('1'); -- rising edge at 10548 ns, change at 10551 ns
    -- rising edge at 13036 ns, now 13037 ns
    wait_edges(baud_div_9600_tb_c - 500 - 3);
    -- rising edge at 13044 ns, check at 13045 ns
    check_edges(1, '0', "T4: before the baud tick");
    -- rising edge at 13052 ns, check at 13053 ns
    check_edges(1, '1', "T4: baud tick");
    -- rising edges 13060 to 13084 ns, checks 13061 to 13085 ns
    check_edges(1 + margin_c, '0', "T4: after the baud tick");
    check_count(3, "T4");

    -- T5: 19200 baud
    -- Does: nothing. The selection stays '1'.
    -- Expects: a baud tick after 13052 + 407 * 8 = 16308 ns. Count 4.
    -- Why: the second rate. It also shows that the selection from T4
    -- was taken at the baud tick at 13052 ns.
    -- Finds: 9600 loaded in both branches; 19200 load without - 1;
    -- package 406 or 408; selection stored only at the reset.
    -- rising edge at 16292 ns, now 16293 ns
    wait_edges(baud_div_19200_tb_c - 3 - margin_c);
    -- rising edge at 16300 ns, check at 16301 ns
    check_edges(1, '0', "T5: before the baud tick");
    -- rising edge at 16308 ns, check at 16309 ns
    check_edges(1, '1', "T5: baud tick");
    -- rising edges 16316 to 16340 ns, checks 16317 to 16341 ns
    check_edges(1 + margin_c, '0', "T5: after the baud tick");
    check_count(4, "T5");

    -- T6: selection changes back to 9600 in the middle of a count
    -- Does: selection '0' at 17919 ns. That is 201 clock periods after
    -- the baud tick at 16308 ns.
    -- Expects: first baud tick after 16308 + 407 * 8 = 19564 ns.
    -- Second baud tick after 19564 + 814 * 8 = 26076 ns. Count 6.
    -- Why: D6 in the other direction. The second baud tick shows that
    -- the new selection was taken at 19564 ns.
    -- Finds: selection never goes back to 9600 (only by the count).
    wait_edges(200 - margin_c); -- rising edge at 17916 ns, now 17917 ns
    set_select('0'); -- rising edge at 17916 ns, change at 17919 ns
    -- rising edge at 19548 ns, now 19549 ns
    wait_edges(baud_div_19200_tb_c - 200 - 3);
    -- rising edge at 19556 ns, check at 19557 ns
    check_edges(1, '0', "T6: before the first baud tick");
    -- rising edge at 19564 ns, check at 19565 ns
    check_edges(1, '1', "T6: first baud tick");
    -- rising edges 19572 to 19596 ns, checks 19573 to 19597 ns
    check_edges(1 + margin_c, '0', "T6: after the first baud tick");
    -- rising edge at 26060 ns, now 26061 ns
    wait_edges(baud_div_9600_tb_c - 3 - margin_c);
    -- rising edge at 26068 ns, check at 26069 ns
    check_edges(1, '0', "T6: before the second baud tick");
    -- rising edge at 26076 ns, check at 26077 ns
    check_edges(1, '1', "T6: second baud tick");
    -- rising edges 26084 to 26108 ns, checks 26085 to 26109 ns
    check_edges(1 + margin_c, '0', "T6: after the second baud tick");
    check_count(6, "T6");

    -- T7: reset during a baud tick
    -- Does: baud tick after 26076 + 814 * 8 = 32588 ns. Reset on at
    -- 32591 ns, off at 32607 ns. Selection '1' from 32591 ns.
    -- Expects: baud_tick_o is '0' at 32592 ns, before the next rising
    -- edge at 32596 ns. Then a baud tick after the first rising edge
    -- after the reset, at 32612 ns. Count 7.
    -- Why: the reset is an asynchronous reset (it works without a
    -- rising edge). The reset comes while the baud tick is '1', so
    -- "at once" can fail. The baud tick at 32588 ns is cut before a
    -- rising edge reads it, so it is not counted.
    -- Finds: no count line in the reset branch; rst_i not in the
    -- sensitivity list; synchronous reset.
    -- rising edge at 32572 ns, now 32573 ns
    wait_edges(baud_div_9600_tb_c - 3 - margin_c);
    -- rising edge at 32580 ns, check at 32581 ns
    check_edges(1, '0', "T7: before the baud tick");
    -- rising edge at 32588 ns, check at 32589 ns
    check_edges(1, '1', "T7: baud tick");
    WAIT FOR clk_period_c / 4; -- rising edge at 32588 ns, now 32591 ns
    rst_s <= '1';
    rate_select_s <= '1';
    WAIT FOR settle_c; -- 32592 ns, no rising edge since the reset
    check(baud_pulse_s = '0', "T7: reset not at once");
    wait_edges(2); -- rising edge at 32604 ns, now 32605 ns
    WAIT FOR clk_period_c / 4; -- rising edge at 32604 ns, now 32607 ns
    rst_s <= '0';
    -- rising edge at 32612 ns, check at 32613 ns
    check_edges(1, '1', "T7: baud tick after the reset");
    -- rising edges 32620 to 32644 ns, checks 32621 to 32645 ns
    check_edges(1 + margin_c, '0', "T7: after the baud tick");
    check_count(7, "T7");

    -- T8: 19200 baud after the reset
    -- Does: nothing. The selection stays '1'.
    -- Expects: a baud tick after 32612 + 407 * 8 = 35868 ns. Count 8.
    -- Why: D10. The dut reads the selection at the first rising edge
    -- after a reset. T2 and T3 showed this only with '0'. A block that
    -- always starts at 9600 would pass them.
    -- Finds: first load after a reset is always 9600.
    -- rising edge at 35852 ns, now 35853 ns
    wait_edges(baud_div_19200_tb_c - 3 - margin_c);
    -- rising edge at 35860 ns, check at 35861 ns
    check_edges(1, '0', "T8: before the baud tick");
    -- rising edge at 35868 ns, check at 35869 ns
    check_edges(1, '1', "T8: baud tick");
    -- rising edges 35876 to 35900 ns, checks 35877 to 35901 ns
    check_edges(1 + margin_c, '0', "T8: after the baud tick");
    check_count(8, "T8");

    -- Result, still at 35901 ns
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

END tb_baud_gen_a;