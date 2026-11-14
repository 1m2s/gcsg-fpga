--! @file  tb_rst_sync.vhd
--! @brief  Self-checking testbench of the reset synchronizer
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;
LIBRARY work;
  USE work.gcsg_pkg.ALL;

--! @brief Testbench has no ports
ENTITY tb_rst_sync_e IS
END tb_rst_sync_e;

--! @brief Clock, stimulus and checks for rst_sync_e
ARCHITECTURE tb_rst_sync_a OF tb_rst_sync_e IS

  CONSTANT clk_period_c : time := 8 ns; --! 125 MHz
  CONSTANT settle_c : time := 1 ns; --! wait before a check

  SIGNAL clk_s : std_logic := '0'; --! clock
  SIGNAL rst_btn_s : std_logic := '1'; --! reset button
  SIGNAL rst_sync_s : std_logic; --! synchronized reset
  SIGNAL sim_end_s : std_logic := '0'; --! stops the clock

BEGIN

  --! @brief Puts the DUT into the tb and connects its signals
  dut : rst_sync_e
    PORT MAP(
      clk_i => clk_s,
      rst_i => rst_btn_s,
      rst_o => rst_sync_s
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

  --! @brief Drives the reset button and checks rst_o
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

  BEGIN

    -- Stimulus = what the testbench does to the button.
    -- Press = button to '1', release = button to '0'.
    -- Times are for clk_period_c = 8 ns and settle_c = 1 ns.
    -- Rising edges: 4, 12, 20, ... ns. Falling: 8, 16, 24, ... ns.

    -- T1: button held, reset must stay on
    -- Stimulus: none, button is '1' from 0 ns.
    -- Expected: reset on after each of 3 rising edges.
    FOR i IN 1 TO 3 LOOP
      WAIT UNTIL clk_s = '1'; -- rising edge at 4, 12, 20 ns
      WAIT FOR settle_c; -- 5, 13, 21 ns
      check(rst_sync_s = '1', "T1: reset off while button held");
    END LOOP;

    -- T2: release between two rising edges (20 and 28 ns)
    -- Stimulus: release at 23 ns.
    -- Expected: reset on after the 1st rising edge, off after the 2nd.
    WAIT FOR clk_period_c / 4; -- 23 ns
    rst_btn_s <= '0'; -- release
    WAIT UNTIL clk_s = '1'; -- 1st rising edge at 28 ns
    WAIT FOR settle_c; -- 29 ns
    check(rst_sync_s = '1', "T2: reset off after only 1 edge");
    WAIT UNTIL clk_s = '1'; -- 2nd rising edge at 36 ns
    WAIT FOR settle_c; -- 37 ns
    check(rst_sync_s = '0', "T2: reset still on after 2 edges");

    -- T3: normal operation, no reset may appear
    -- Stimulus: none, button stays '0'.
    -- Expected: reset off after each of 5 rising edges.
    FOR i IN 1 TO 5 LOOP
      WAIT UNTIL clk_s = '1'; -- rising edge at 44, 52, 60, 68, 76 ns
      WAIT FOR settle_c; -- 45, 53, 61, 69, 77 ns
      check(rst_sync_s = '0', "T3: reset on without button");
    END LOOP;

    -- T4: short press between two rising edges (76 and 84 ns)
    -- Stimulus: press at 79 ns, release at 80 ns, clock is high.
    -- Expected: reset on at once, then off after 2 rising edges.
    WAIT FOR clk_period_c / 4; -- 79 ns
    rst_btn_s <= '1'; -- press
    WAIT FOR settle_c; -- 80 ns, no rising edge since the press
    check(rst_sync_s = '1', "T4: reset not on at once");
    rst_btn_s <= '0'; -- release
    WAIT UNTIL clk_s = '1'; -- 1st rising edge at 84 ns
    WAIT FOR settle_c; -- 85 ns
    check(rst_sync_s = '1', "T4: reset off after only 1 edge");
    WAIT UNTIL clk_s = '1'; -- 2nd rising edge at 92 ns
    WAIT FOR settle_c; -- 93 ns
    check(rst_sync_s = '0', "T4: reset still on after 2 edges");

    -- T5: short press at a falling edge
    -- Stimulus: press at 96 ns, release at 97 ns, clock is low.
    -- Expected: same as T4.
    WAIT UNTIL clk_s = '0'; -- falling edge at 96 ns
    rst_btn_s <= '1'; -- press
    WAIT FOR settle_c; -- 97 ns, no rising edge since the press
    check(rst_sync_s = '1', "T5: reset not on at once");
    rst_btn_s <= '0'; -- release
    WAIT UNTIL clk_s = '1'; -- 1st rising edge at 100 ns
    WAIT FOR settle_c; -- 101 ns
    check(rst_sync_s = '1', "T5: reset off after only 1 edge");
    WAIT UNTIL clk_s = '1'; -- 2nd rising edge at 108 ns
    WAIT FOR settle_c; -- 109 ns
    check(rst_sync_s = '0', "T5: reset still on after 2 edges");

    -- Result, still at 109 ns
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

END tb_rst_sync_a;