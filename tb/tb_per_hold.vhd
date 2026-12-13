--! @file  tb_per_hold.vhd
--! @brief  Self-checking testbench of the period hold block
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;
LIBRARY work;
  USE work.gcsg_pkg.ALL;

--! @brief Testbench has no ports
ENTITY tb_per_hold_e IS
END tb_per_hold_e;

--! @brief Clock, stimulus and checks for per_hold_e
ARCHITECTURE tb_per_hold_a OF tb_per_hold_e IS

  CONSTANT clk_period_c : time := 8 ns; --! 125 MHz
  CONSTANT settle_c : time := 1 ns; --! wait before a check
  CONSTANT margin_c : positive := 3; --! extra rising edges after an event

  SIGNAL clk_s : std_logic := '0'; --! clock
  SIGNAL rst_s : std_logic := '1'; --! reset, wire for rst_i
  --! count of the DataPath, wire for period_i
  SIGNAL count_s : period_t := (OTHERS => '0');
  SIGNAL latch_s : std_logic := '0'; --! latch pulse, wire for latch_i
  SIGNAL period_out_s : period_t; --! wire for period_o
  SIGNAL status_out_s : register_byte_t; --! wire for status_o
  SIGNAL sim_end_s : std_logic := '0'; --! stops the clock

BEGIN

  --! @brief Puts the DUT into the tb and connects its signals
  dut : per_hold_e
    PORT MAP(
      clk_i => clk_s,
      rst_i => rst_s,
      period_i => count_s,
      latch_i => latch_s,
      period_o => period_out_s,
      status_o => status_out_s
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

  --! @brief Plays the DataPath and checks period_o and status_o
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

    --! @brief Checks the stored period and STATUS now, one check per
    --! output
    PROCEDURE check_outputs (period_i : IN period_t;
      status_i : IN register_byte_t; msg_i : IN string) IS
    BEGIN
      check(period_out_s = period_i, msg_i & ": period_o");
      check(status_out_s = status_i, msg_i & ": status_o");
    END PROCEDURE check_outputs;

    --! @brief Does these two checks after each of n_i rising edges
    PROCEDURE check_edges (n_i : IN positive; period_i : IN period_t;
      status_i : IN register_byte_t; msg_i : IN string) IS
    BEGIN
      FOR i IN 1 TO n_i LOOP
        WAIT UNTIL clk_s = '1';
        WAIT FOR settle_c;
        check_outputs(period_i, status_i, msg_i);
      END LOOP;
    END PROCEDURE check_edges;

  BEGIN

    -- Times are for clk_period_c = 8 ns and margin_c = 3.
    -- Rising edges: 4, 12, 20, ... ns. A check is 1 ns after its edge.
    -- period_i and latch_i change 3 ns after a rising edge.
    -- STATUS is x"02" when a period is stored: bit 1 is the valid bit
    -- (status_valid_bit_c), all other bits are '0'.
    -- Time comments: first the rising edge, then the action.

    -- T1: reset
    -- Does: the reset is on from 0 ns to 23 ns.
    -- Expects: period_o 0 and status_o x"00" at the rising edges 4, 12
    -- and 20 ns.
    -- Why: every later test starts from this known state.
    -- Finds: an output without a reset value.
    -- rising edges 4 to 20 ns, checks 5 to 21 ns
    check_edges(3, x"00000000", x"00", "T1: during the reset");
    WAIT FOR clk_period_c / 4; -- rising edge at 20 ns, now 23 ns
    rst_s <= '0';

    -- T2: count without a latch pulse
    -- Does: period_i is x"00001234" from 23 ns on, latch_i stays '0'.
    -- Expects: period_o 0 and status_o x"00" at the rising edges 28, 36
    -- and 44 ns.
    -- Why: the DataPath counts all the time. Only the count at the
    -- latch pulse is a period.
    -- Finds: period_i goes through without the pulse; the valid bit is
    -- set without the pulse.
    count_s <= x"00001234"; -- still 23 ns
    -- rising edges 28 to 44 ns, checks 29 to 45 ns
    check_edges(3, x"00000000", x"00", "T2: no latch pulse");

    -- T3: first period
    -- Does: period_i x"00004799" and latch_i '1' at 47 ns. At 55 ns
    -- latch_i '0' and period_i 0, as the DataPath clears its count.
    -- Expects: period_o x"00004799" and status_o x"02" after the rising
    -- edge at 52 ns, and the same at 60, 68 and 76 ns.
    -- Why: the pulse is one clock period long and the count is gone one
    -- clock period later. The PC reads four registers one after the
    -- other, so the period must stay.
    -- Finds: the period is not stored; it is cleared with the count; the
    -- valid bit on a wrong place in STATUS.
    WAIT FOR clk_period_c / 4; -- rising edge at 44 ns, now 47 ns
    count_s <= x"00004799";
    latch_s <= '1';
    -- rising edge at 52 ns, check at 53 ns
    check_edges(1, x"00004799", x"02", "T3: latch pulse");
    WAIT FOR clk_period_c / 4; -- rising edge at 52 ns, now 55 ns
    count_s <= x"00000000";
    latch_s <= '0';
    -- rising edges 60 to 76 ns, checks 61 to 77 ns
    check_edges(margin_c, x"00004799", x"02", "T3: after the pulse");

    -- T4: second period
    -- Does: period_i x"00012345" and latch_i '1' at 79 ns, latch_i '0'
    -- at 87 ns.
    -- Expects: period_o x"00012345" after the rising edge at 84 ns,
    -- status_o stays x"02".
    -- Why: a new period takes the place of the old one.
    -- Finds: only the first period is stored.
    WAIT FOR clk_period_c / 4; -- rising edge at 76 ns, now 79 ns
    count_s <= x"00012345";
    latch_s <= '1';
    -- rising edge at 84 ns, check at 85 ns
    check_edges(1, x"00012345", x"02", "T4: second latch pulse");
    WAIT FOR clk_period_c / 4; -- rising edge at 84 ns, now 87 ns
    latch_s <= '0';

    -- T5: reset in a run
    -- Does: reset on at 93 ns, off at 95 ns: 2 ns, with no edge of the
    -- clock in between.
    -- Expects: at 94 ns, at once: period_o 0 and status_o x"00".
    -- Why: after a reset the PC must not read an old period as valid.
    -- Finds: the reset is synchronous; the valid bit is not reset.
    -- rising edge at 92 ns, check at 93 ns
    check_edges(1, x"00012345", x"02", "T5: before the reset");
    rst_s <= '1';
    WAIT FOR settle_c; -- 94 ns, no rising edge since the reset
    check_outputs(x"00000000", x"00", "T5: reset at once");
    WAIT FOR settle_c; -- 95 ns, 1 ns before the falling edge
    rst_s <= '0';

    -- Result, still at 95 ns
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

END tb_per_hold_a;
