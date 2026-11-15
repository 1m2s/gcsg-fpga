--! @file  tb_sens_in.vhd
--! @brief  Self-checking testbench of the sensor input
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;
LIBRARY work;
  USE work.gcsg_pkg.ALL;

--! @brief Testbench has no ports
ENTITY tb_sens_in_e IS
END tb_sens_in_e;

--! @brief Clock, stimulus and checks for sens_in_e
ARCHITECTURE tb_sens_in_a OF tb_sens_in_e IS

  CONSTANT clk_period_c : time := 8 ns; --! 125 MHz
  CONSTANT settle_c : time := 1 ns; --! wait before a check
  CONSTANT deb_tb_c : positive := 10; --! small limit for the test

  SIGNAL clk_s : std_logic := '0'; --! clock
  SIGNAL rst_s : std_logic := '1'; --! reset
  SIGNAL sens_s : std_logic := '0'; --! light gate, '1' = beam blocked
  SIGNAL pulse_s : std_logic; --! wire for pass_o; pass_s is inside the dut
  SIGNAL sim_end_s : std_logic := '0'; --! stops the clock

BEGIN

  --! @brief Puts the DUT into the tb with a small limit
  dut : sens_in_e
    GENERIC MAP(
      deb_cycles_g => deb_tb_c
    )
    PORT MAP(
      clk_i => clk_s,
      rst_i => rst_s,
      sens_i => sens_s,
      pass_o => pulse_s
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

  --! @brief Drives the light gate and checks pass_o at every tick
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

    --! @brief Checks pass_o after each of n_i rising edges
    PROCEDURE check_ticks (n_i : IN positive; val_i : IN std_logic;
      msg_i : IN string) IS
    BEGIN
      FOR i IN 1 TO n_i LOOP
        WAIT UNTIL clk_s = '1';
        WAIT FOR settle_c;
        check(pulse_s = val_i, msg_i);
      END LOOP;
    END PROCEDURE check_ticks;

    --! @brief Changes the light gate 2 ns after the call (3 ns after an edge)
    PROCEDURE set_sens (val_i : IN std_logic) IS
    BEGIN
      WAIT FOR clk_period_c / 4;
      sens_s <= val_i;
    END PROCEDURE set_sens;

  BEGIN

    -- Times are for clk_period_c = 8 ns and deb_tb_c = 10.
    -- Rising edges: 4, 12, 20, ... ns. sens_s changes 3 ns after one.
    -- Pulse rule: pass_o is '1' after the 13th rising edge (N + 3)
    -- after a change that stays for at least 10 ticks.
    -- Time comments: first the rising edge, then the action.

    -- T1: reset, beam free
    -- Stimulus: reset on, then off. sens_s stays '0'.
    -- Expected: no pulse during and after the reset.
    -- rising edges 4 to 20 ns, checks 5 to 21 ns
    check_ticks(3, '0', "T1: pulse during reset");
    WAIT FOR clk_period_c / 4; -- rising edge at 20 ns, now 23 ns
    rst_s <= '0';
    -- rising edges 28 to 132 ns, checks 29 to 133 ns
    check_ticks(deb_tb_c + 4, '0', "T1: pulse after reset");

    -- T2: pulse much shorter than the limit
    -- Stimulus: beam blocked for 3 ticks.
    -- Expected: no pulse.
    set_sens('1'); -- rising edge at 132 ns, change at 135 ns
    -- rising edges 140 to 156 ns, checks 141 to 157 ns
    check_ticks(3, '0', "T2: pulse during short block");
    set_sens('0'); -- rising edge at 156 ns, change at 159 ns
    -- rising edges 164 to 268 ns, checks 165 to 269 ns
    check_ticks(deb_tb_c + 4, '0', "T2: pulse after short block");

    -- T3: pulse one tick shorter than the limit
    -- Stimulus: beam blocked for 9 ticks.
    -- Expected: no pulse.
    set_sens('1'); -- rising edge at 268 ns, change at 271 ns
    -- rising edges 276 to 340 ns, checks 277 to 341 ns
    check_ticks(deb_tb_c - 1, '0', "T3: pulse during N-1 block");
    set_sens('0'); -- rising edge at 340 ns, change at 343 ns
    -- rising edges 348 to 452 ns, checks 349 to 453 ns
    check_ticks(deb_tb_c + 4, '0', "T3: pulse after N-1 block");

    -- T4: pulse exactly as long as the limit
    -- Stimulus: beam blocked for 10 ticks, then free.
    -- Expected: one pulse at the 13th tick, none when the beam is free.
    set_sens('1'); -- rising edge at 452 ns, change at 455 ns
    -- rising edges 460 to 532 ns, checks 461 to 533 ns
    check_ticks(deb_tb_c, '0', "T4: pulse too early");
    set_sens('0'); -- rising edge at 532 ns, change at 535 ns
    -- rising edges 540 to 548 ns, checks 541 to 549 ns
    check_ticks(2, '0', "T4: pulse too early");
    -- rising edge at 556 ns, check at 557 ns
    check_ticks(1, '1', "T4: no pulse at the 13th tick");
    -- rising edge at 564 ns, check at 565 ns
    check_ticks(1, '0', "T4: pulse longer than one tick");
    -- rising edges 572 to 724 ns, checks 573 to 725 ns
    check_ticks(2 * deb_tb_c, '0', "T4: pulse when beam free");

    -- T5: long interruption with bounces at the start and the end
    -- Stimulus: 1 for 3, 0 for 1, 1 for 2, 0 for 1, then 1 for 24
    -- ticks; at the end 0 for 2, 1 for 1, then 0.
    -- Expected: one pulse, 13 ticks after the last change to '1'.
    set_sens('1'); -- rising edge at 724 ns, change at 727 ns
    -- rising edges 732 to 748 ns, checks 733 to 749 ns
    check_ticks(3, '0', "T5: pulse from bounce");
    set_sens('0'); -- rising edge at 748 ns, change at 751 ns
    -- rising edge at 756 ns, check at 757 ns
    check_ticks(1, '0', "T5: pulse from bounce");
    set_sens('1'); -- rising edge at 756 ns, change at 759 ns
    -- rising edges 764 to 772 ns, checks 765 to 773 ns
    check_ticks(2, '0', "T5: pulse from bounce");
    set_sens('0'); -- rising edge at 772 ns, change at 775 ns
    -- rising edge at 780 ns, check at 781 ns
    check_ticks(1, '0', "T5: pulse from bounce");
    set_sens('1'); -- rising edge at 780 ns, change at 783 ns
    -- rising edges 788 to 876 ns, checks 789 to 877 ns
    check_ticks(deb_tb_c + 2, '0', "T5: pulse too early");
    -- rising edge at 884 ns, check at 885 ns
    check_ticks(1, '1', "T5: no pulse at the 13th tick");
    -- rising edge at 892 ns, check at 893 ns
    check_ticks(1, '0', "T5: pulse longer than one tick");
    -- rising edges 900 to 1052 ns, checks 901 to 1053 ns
    check_ticks(2 * deb_tb_c, '0', "T5: second pulse while blocked");
    set_sens('0'); -- rising edge at 1052 ns, change at 1055 ns
    -- rising edges 1060 to 1068 ns, checks 1061 to 1069 ns
    check_ticks(2, '0', "T5: pulse from end bounce");
    set_sens('1'); -- rising edge at 1068 ns, change at 1071 ns
    -- rising edge at 1076 ns, check at 1077 ns
    check_ticks(1, '0', "T5: pulse from end bounce");
    set_sens('0'); -- rising edge at 1076 ns, change at 1079 ns
    -- rising edges 1084 to 1236 ns, checks 1085 to 1237 ns
    check_ticks(2 * deb_tb_c, '0', "T5: pulse when beam free");

    -- T6: beam blocked during the reset
    -- Stimulus: reset on and beam blocked, then reset off.
    -- Expected: one pulse at the 13th tick after the reset.
    set_sens('1'); -- rising edge at 1236 ns, change at 1239 ns
    rst_s <= '1';
    -- rising edges 1244 to 1260 ns, checks 1245 to 1261 ns
    check_ticks(3, '0', "T6: pulse during reset");
    WAIT FOR clk_period_c / 4; -- rising edge at 1260 ns, now 1263 ns
    rst_s <= '0';
    -- rising edges 1268 to 1356 ns, checks 1269 to 1357 ns
    check_ticks(deb_tb_c + 2, '0', "T6: pulse too early");
    -- rising edge at 1364 ns, check at 1365 ns
    check_ticks(1, '1', "T6: no pulse at the 13th tick");
    -- rising edge at 1372 ns, check at 1373 ns
    check_ticks(1, '0', "T6: pulse longer than one tick");

    -- Result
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

END tb_sens_in_a;