--! @file  tb_uart_tx.vhd
--! @brief  Self-checking testbench of the UART transmitter
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;
LIBRARY work;
  USE work.gcsg_pkg.ALL;

--! @brief Testbench has no ports
ENTITY tb_uart_tx_e IS
END tb_uart_tx_e;

--! @brief Clock, stimulus, pulse counter and checks for uart_tx_e
ARCHITECTURE tb_uart_tx_a OF tb_uart_tx_e IS

  CONSTANT clk_period_c : time := 8 ns; --! 125 MHz
  CONSTANT settle_c : time := 1 ns; --! wait before a check
  --
  --! expected clock periods of one bit at 9600 baud: 16 baud ticks of 814
  CONSTANT bit_time_9600_tb_c : positive := 13024;
  --! expected clock periods of one bit at 19200 baud: 16 baud ticks of 407
  CONSTANT bit_time_19200_tb_c : positive := 6512;
  CONSTANT margin_c : positive := 3; --! extra rising edges after an event

  SIGNAL clk_s : std_logic := '0'; --! clock
  SIGNAL rst_s : std_logic := '1'; --! reset
  SIGNAL rate_select_s : std_logic := '0'; --! wire for baud_select_i
  SIGNAL baud_pulse_s : std_logic; --! baud tick, from baud_gen to the dut
  --
  --! wire for tx_data_i
  SIGNAL data_byte_s : uart_byte_t := (OTHERS => '0');
  SIGNAL start_pulse_s : std_logic := '0'; --! wire for tx_start_i
  SIGNAL serial_line_s : std_logic; --! wire for tx_line_o
  SIGNAL done_pulse_s : std_logic; --! wire for tx_done_o
  SIGNAL done_count_s : natural := 0; --! done pulses since 0 ns
  SIGNAL sim_end_s : std_logic := '0'; --! stops the clock

BEGIN

  -- The wires of the outputs are not named tx_line_s and tx_done_s:
  -- these names are signals inside the dut.

  --! @brief The real baud generator gives the baud tick to the DUT
  baud : baud_gen_e
    PORT MAP(
      clk_i => clk_s,
      rst_i => rst_s,
      baud_select_i => rate_select_s,
      baud_tick_o => baud_pulse_s
    );

  --! @brief Puts the DUT into the tb, it has no generics
  dut : uart_tx_e
    PORT MAP(
      clk_i => clk_s,
      rst_i => rst_s,
      baud_tick_i => baud_pulse_s,
      tx_data_i => data_byte_s,
      tx_start_i => start_pulse_s,
      tx_line_o => serial_line_s,
      tx_done_o => done_pulse_s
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

  --! @brief Counts the rising edges at which tx_done_o is read as '1'
  count_p : PROCESS(clk_s)
  BEGIN
    IF (clk_s'event AND clk_s = '1') THEN
      IF (done_pulse_s = '1') THEN
        done_count_s <= done_count_s + 1;
      END IF;
    END IF;
  END PROCESS count_p;

  --! @brief Sends the bytes and checks the line and the done pulse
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

    --! @brief Checks the two outputs, one check per output
    PROCEDURE check_outputs (line_i : IN std_logic; done_i : IN std_logic;
      msg_i : IN string) IS
    BEGIN
      check(serial_line_s = line_i, msg_i & ": tx_line_o");
      check(done_pulse_s = done_i, msg_i & ": tx_done_o");
    END PROCEDURE check_outputs;

    --! @brief Checks the two outputs after each of n_i rising edges
    PROCEDURE check_edges (n_i : IN positive; line_i : IN std_logic;
      done_i : IN std_logic; msg_i : IN string) IS
    BEGIN
      FOR i IN 1 TO n_i LOOP
        WAIT UNTIL clk_s = '1';
        WAIT FOR settle_c;
        check_outputs(line_i, done_i, msg_i);
      END LOOP;
    END PROCEDURE check_edges;

    --! @brief Checks the number of done pulses since 0 ns
    PROCEDURE check_count (count_i : IN natural; msg_i : IN string) IS
    BEGIN
      check(done_count_s = count_i, msg_i & ": done pulses");
    END PROCEDURE check_count;

    --! @brief Waits for n_i rising edges and settle_c, without a check
    PROCEDURE wait_edges (n_i : IN positive) IS
    BEGIN
      FOR i IN 1 TO n_i LOOP
        WAIT UNTIL clk_s = '1';
      END LOOP;
      WAIT FOR settle_c;
    END PROCEDURE wait_edges;

    --! @brief Puts byte_i on tx_data_i and sets tx_start_i to '1', both
    --! 2 ns after the call. tx_start_i is '1' for one clock period.
    PROCEDURE send_byte (byte_i : IN uart_byte_t) IS
    BEGIN
      WAIT FOR clk_period_c / 4;
      data_byte_s <= byte_i;
      start_pulse_s <= '1', '0' AFTER clk_period_c;
    END PROCEDURE send_byte;

  BEGIN

    -- Times are for clk_period_c = 8 ns and margin_c = 3.
    -- Rising edges: 4, 12, 20, ... ns. A check is 1 ns after its edge.
    -- tx_data_i and tx_start_i change 3 ns after a rising edge and are
    -- read at the next one, 5 ns later.
    -- The baud tick comes from the real baud_gen: every 814 clock
    -- periods at 9600 baud, every 407 at 19200 baud. One bit is 16 baud
    -- ticks.
    -- "After the rising edge at x": the output has the new value from
    -- this edge on.
    -- E = the rising edge after which tx_done_o is '1'.
    -- A change of the line and the pulse are checked at the rising
    -- edge before, at the event and at 1 + margin_c rising edges after
    -- it. Each of these rising edges checks both outputs.
    -- After such a check the testbench stands 1 + margin_c rising edges
    -- after the event. The next two checks wait for 2 rising edges.
    -- So the wait to an event one bit later is the bit time - 3 -
    -- margin_c.
    -- The stretches between two events are not checked edge by edge.
    -- A pulse at a wrong place is found by the count.
    -- The count runs from 0 ns. A reset does not clear it.
    -- Time comments: first the rising edge, then the action.

    -- T1: reset
    -- Does: reset is on from 0 ns to 23 ns. Nothing is sent.
    -- Expects: the line is '1' and there is no pulse at the rising edges
    -- 4, 12 and 20 ns.
    -- Why: every later test starts from this known state. An idle line
    -- must be '1', a '0' is a start bit for the PC.
    -- Finds: line reset to '0'; no default for tx_done_s in output_p.
    -- rising edges 4 to 20 ns, checks 5 to 21 ns
    check_edges(3, '1', '0', "T1: during the reset");
    WAIT FOR clk_period_c / 4; -- rising edge at 20 ns, now 23 ns
    rst_s <= '0';

    -- T2: one frame at 9600 baud
    -- Does: x"57" is sent. The start is read at 13060 ns, at the same
    -- rising edge as a baud tick. At 13061 ns the byte input changes to
    -- x"A8".
    -- Expects: start bit '0' after 13068 ns. Then the data bits, bit 0
    -- first: 1, 1, 1, 0, 1, 0, 1, 0. The line changes after 117260,
    -- 429836, 534028, 638220, 742412 and 846604 ns. Stop bit '1' after
    -- 950796 ns. Each bit is 13024 clock periods. Pulse after 1054980 ns
    -- for one clock period. Count 1.
    -- Why: this is the basic job of the block and the specification row
    -- tb_uartTx. The line comes from a flip-flop, so it is one rising
    -- edge behind the state. The byte must be valid only at the rising
    -- edge that reads the start (UT10).
    -- Finds: bit 7 first; 7 data bits; no stop bit; bit time 15 baud
    -- ticks; pulse one clock period late; pulse two clock periods long;
    -- line without flip-flop; register still loads in start_st.
    wait_edges(1629); -- rising edge at 13052 ns, now 13053 ns
    send_byte(x"57"); -- rising edge at 13052 ns, '1' at 13055 ns
    -- rising edge at 13060 ns, check at 13061 ns
    check_edges(1, '1', '0', "T2: before the start bit");
    data_byte_s <= x"A8"; -- rising edge at 13060 ns, now 13061 ns
    -- rising edge at 13068 ns, check at 13069 ns
    check_edges(1, '0', '0', "T2: start bit");
    -- rising edges 13076 to 13100 ns, checks 13077 to 13101 ns
    check_edges(1 + margin_c, '0', '0', "T2: after the start bit");
    -- rising edge at 117244 ns, now 117245 ns
    wait_edges(bit_time_9600_tb_c - 3 - margin_c);
    -- rising edge at 117252 ns, check at 117253 ns
    check_edges(1, '0', '0', "T2: before bit 0");
    -- rising edge at 117260 ns, check at 117261 ns
    check_edges(1, '1', '0', "T2: bit 0");
    -- rising edges 117268 to 117292 ns, checks 117269 to 117293 ns
    check_edges(1 + margin_c, '1', '0', "T2: after bit 0");
    -- rising edge at 429820 ns, now 429821 ns
    wait_edges(3 * bit_time_9600_tb_c - 3 - margin_c);
    -- rising edge at 429828 ns, check at 429829 ns
    check_edges(1, '1', '0', "T2: before bit 3");
    -- rising edge at 429836 ns, check at 429837 ns
    check_edges(1, '0', '0', "T2: bit 3");
    -- rising edges 429844 to 429868 ns, checks 429845 to 429869 ns
    check_edges(1 + margin_c, '0', '0', "T2: after bit 3");
    -- rising edge at 534012 ns, now 534013 ns
    wait_edges(bit_time_9600_tb_c - 3 - margin_c);
    -- rising edge at 534020 ns, check at 534021 ns
    check_edges(1, '0', '0', "T2: before bit 4");
    -- rising edge at 534028 ns, check at 534029 ns
    check_edges(1, '1', '0', "T2: bit 4");
    -- rising edges 534036 to 534060 ns, checks 534037 to 534061 ns
    check_edges(1 + margin_c, '1', '0', "T2: after bit 4");
    -- rising edge at 638204 ns, now 638205 ns
    wait_edges(bit_time_9600_tb_c - 3 - margin_c);
    -- rising edge at 638212 ns, check at 638213 ns
    check_edges(1, '1', '0', "T2: before bit 5");
    -- rising edge at 638220 ns, check at 638221 ns
    check_edges(1, '0', '0', "T2: bit 5");
    -- rising edges 638228 to 638252 ns, checks 638229 to 638253 ns
    check_edges(1 + margin_c, '0', '0', "T2: after bit 5");
    -- rising edge at 742396 ns, now 742397 ns
    wait_edges(bit_time_9600_tb_c - 3 - margin_c);
    -- rising edge at 742404 ns, check at 742405 ns
    check_edges(1, '0', '0', "T2: before bit 6");
    -- rising edge at 742412 ns, check at 742413 ns
    check_edges(1, '1', '0', "T2: bit 6");
    -- rising edges 742420 to 742444 ns, checks 742421 to 742445 ns
    check_edges(1 + margin_c, '1', '0', "T2: after bit 6");
    -- rising edge at 846588 ns, now 846589 ns
    wait_edges(bit_time_9600_tb_c - 3 - margin_c);
    -- rising edge at 846596 ns, check at 846597 ns
    check_edges(1, '1', '0', "T2: before bit 7");
    -- rising edge at 846604 ns, check at 846605 ns
    check_edges(1, '0', '0', "T2: bit 7");
    -- rising edges 846612 to 846636 ns, checks 846613 to 846637 ns
    check_edges(1 + margin_c, '0', '0', "T2: after bit 7");
    -- rising edge at 950780 ns, now 950781 ns
    wait_edges(bit_time_9600_tb_c - 3 - margin_c);
    -- rising edge at 950788 ns, check at 950789 ns
    check_edges(1, '0', '0', "T2: before the stop bit");
    -- rising edge at 950796 ns, check at 950797 ns
    check_edges(1, '1', '0', "T2: stop bit");
    -- rising edges 950804 to 950828 ns, checks 950805 to 950829 ns
    check_edges(1 + margin_c, '1', '0', "T2: after the stop bit");
    -- rising edge at 1054964 ns, now 1054965 ns
    wait_edges(bit_time_9600_tb_c - 4 - margin_c);
    -- rising edge at 1054972 ns, check at 1054973 ns
    check_edges(1, '1', '0', "T2: before the pulse");
    -- rising edge at 1054980 ns, check at 1054981 ns
    check_edges(1, '1', '1', "T2: pulse");
    -- rising edges 1054988 to 1055012 ns, checks 1054989 to 1055013 ns
    check_edges(1 + margin_c, '1', '0', "T2: after the pulse");
    check_count(1, "T2");

    -- T3: two bytes back to back
    -- Does: x"A8" is sent, its start is read at 1057380 ns. Its pulse
    -- comes after E = 2096900 ns. Then x"57" is sent, its start is read
    -- at E + 2 = 2096916 ns.
    -- Expects: line '0' after E + 3 = 2096924 ns. Bit 0 after E + 13025 =
    -- 2201100 ns, so this start bit is 13022 clock periods. Second pulse
    -- after E + 130240 = 3138820 ns. Count 3.
    -- Why: this is how a Moore tx_seq sends a message: it reads the pulse
    -- at E + 1, so its start is read at E + 2 (UT4). This start is not
    -- read at the rising edge of a baud tick, so the start bit is shorter
    -- (UT1).
    -- Finds: one more state after done_st; register loads only from the
    -- second clock period of idle_st.
    wait_edges(298 - margin_c); -- rising edge at 1057372 ns, now 1057373 ns
    send_byte(x"A8"); -- rising edge at 1057372 ns, '1' at 1057375 ns
    -- rising edge at 2096884 ns, now 2096885 ns
    wait_edges(10 * bit_time_9600_tb_c - 300 - 1);
    -- rising edge at 2096892 ns, check at 2096893 ns
    check_edges(1, '1', '0', "T3: before the first pulse");
    -- rising edge at 2096900 ns, check at 2096901 ns
    check_edges(1, '1', '1', "T3: first pulse");
    -- rising edge at 2096908 ns, check at 2096909 ns
    check_edges(1, '1', '0', "T3: after the first pulse");
    send_byte(x"57"); -- rising edge at 2096908 ns, '1' at 2096911 ns
    -- rising edge at 2096916 ns, check at 2096917 ns
    check_edges(1, '1', '0', "T3: before the start bit");
    -- rising edge at 2096924 ns, check at 2096925 ns
    check_edges(1, '0', '0', "T3: start bit");
    -- rising edges 2096932 to 2096956 ns, checks 2096933 to 2096957 ns
    check_edges(1 + margin_c, '0', '0', "T3: after the start bit");
    -- rising edge at 2201084 ns, now 2201085 ns
    wait_edges(bit_time_9600_tb_c - 5 - margin_c);
    -- rising edge at 2201092 ns, check at 2201093 ns
    check_edges(1, '0', '0', "T3: before bit 0");
    -- rising edge at 2201100 ns, check at 2201101 ns
    check_edges(1, '1', '0', "T3: bit 0");
    -- rising edges 2201108 to 2201132 ns, checks 2201109 to 2201133 ns
    check_edges(1 + margin_c, '1', '0', "T3: after bit 0");
    -- rising edge at 3138804 ns, now 3138805 ns
    wait_edges(9 * bit_time_9600_tb_c - 4 - margin_c);
    -- rising edge at 3138812 ns, check at 3138813 ns
    check_edges(1, '1', '0', "T3: before the second pulse");
    -- rising edge at 3138820 ns, check at 3138821 ns
    check_edges(1, '1', '1', "T3: second pulse");
    -- rising edges 3138828 to 3138852 ns, checks 3138829 to 3138853 ns
    check_edges(1 + margin_c, '1', '0', "T3: after the second pulse");
    check_count(3, "T3");

    -- T4: starts that are ignored
    -- Does: x"57" is sent, its start is read at 3141220 ns. A start with
    -- x"A8" is read at 3349604 ns, in data bit 1. Two more starts are
    -- read at E = 4180740 ns and at E + 1 = 4180748 ns.
    -- Expects: the line stays '1' around 3349604 ns. One pulse after
    -- 4180740 ns. No new frame after it, the line stays '1'. Count 4.
    -- Why: decisions UT4 and UT5. A start is read only in idle_st. A
    -- start in a frame, at E (stop_st) or at E + 1 (done_st) is lost.
    -- Finds: start read in every state; start read in done_st; register
    -- loads at every start; a start in a frame is stored.
    wait_edges(298 - margin_c); -- rising edge at 3141212 ns, now 3141213 ns
    send_byte(x"57"); -- rising edge at 3141212 ns, '1' at 3141215 ns
    -- rising edge at 3349588 ns, now 3349589 ns
    wait_edges(2 * bit_time_9600_tb_c - 1);
    -- rising edge at 3349596 ns, check at 3349597 ns
    check_edges(1, '1', '0', "T4: before the start in the frame");
    send_byte(x"A8"); -- rising edge at 3349596 ns, '1' at 3349599 ns
    -- rising edge at 3349604 ns, check at 3349605 ns
    check_edges(1, '1', '0', "T4: start in the frame");
    -- rising edges 3349612 to 3349636 ns, checks 3349613 to 3349637 ns
    check_edges(1 + margin_c, '1', '0', "T4: after the start in the frame");
    -- rising edge at 4180724 ns, now 4180725 ns
    wait_edges(8 * bit_time_9600_tb_c - 300 - 3 - margin_c);
    -- rising edge at 4180732 ns, check at 4180733 ns
    check_edges(1, '1', '0', "T4: before the pulse");
    send_byte(x"A8"); -- rising edge at 4180732 ns, '1' at 4180735 ns
    -- rising edge at 4180740 ns, check at 4180741 ns
    check_edges(1, '1', '1', "T4: pulse");
    send_byte(x"A8"); -- rising edge at 4180740 ns, '1' at 4180743 ns
    -- rising edges 4180748 to 4180772 ns, checks 4180749 to 4180773 ns
    check_edges(1 + margin_c, '1', '0', "T4: after the pulse");
    check_count(4, "T4");

    -- T5: reset in a frame
    -- Does: x"57" is sent, its start is read at 4183140 ns. Reset on at
    -- 4599911 ns, in data bit 3 while the line is '0'. Reset off at
    -- 4599927 ns. Then x"57" is sent again, its start is read at
    -- 4602340 ns, 300 clock periods after a baud tick.
    -- Expects: line '1' and no pulse at 4599912 ns, before the next
    -- rising edge at 4599916 ns. No pulse of the broken frame. New frame:
    -- start bit after 4602348 ns, pulse after 5641860 ns, 129940 clock
    -- periods after its start. Count 5.
    -- Why: the reset is an asynchronous reset (it works without a rising
    -- edge). It comes while the line is '0', so "at once" can fail. The
    -- new frame is 300 clock periods shorter than 130240: its start bit
    -- is shorter (UT1).
    -- Finds: state_p without reset; tx_line_p without reset or with a
    -- synchronous reset; rst_i not in the sensitivity list of tx_line_p.
    wait_edges(298 - margin_c); -- rising edge at 4183132 ns, now 4183133 ns
    send_byte(x"57"); -- rising edge at 4183132 ns, '1' at 4183135 ns
    -- rising edge at 4599900 ns, now 4599901 ns
    wait_edges(4 * bit_time_9600_tb_c);
    -- rising edge at 4599908 ns, check at 4599909 ns
    check_edges(1, '0', '0', "T5: before the reset");
    WAIT FOR clk_period_c / 4; -- rising edge at 4599908 ns, now 4599911 ns
    rst_s <= '1';
    WAIT FOR settle_c; -- 4599912 ns, no rising edge since the reset
    check_outputs('1', '0', "T5: reset not at once");
    wait_edges(2); -- rising edge at 4599924 ns, now 4599925 ns
    WAIT FOR clk_period_c / 4; -- rising edge at 4599924 ns, now 4599927 ns
    rst_s <= '0';
    wait_edges(301); -- rising edge at 4602332 ns, now 4602333 ns
    send_byte(x"57"); -- rising edge at 4602332 ns, '1' at 4602335 ns
    -- rising edge at 4602340 ns, check at 4602341 ns
    check_edges(1, '1', '0', "T5: before the start bit");
    -- rising edge at 4602348 ns, check at 4602349 ns
    check_edges(1, '0', '0', "T5: start bit");
    -- rising edges 4602356 to 4602380 ns, checks 4602357 to 4602381 ns
    check_edges(1 + margin_c, '0', '0', "T5: after the start bit");
    -- rising edge at 5641844 ns, now 5641845 ns
    wait_edges(10 * bit_time_9600_tb_c - 300 - 4 - margin_c);
    -- rising edge at 5641852 ns, check at 5641853 ns
    check_edges(1, '1', '0', "T5: before the pulse");
    -- rising edge at 5641860 ns, check at 5641861 ns
    check_edges(1, '1', '1', "T5: pulse");
    -- rising edges 5641868 to 5641892 ns, checks 5641869 to 5641893 ns
    check_edges(1 + margin_c, '1', '0', "T5: after the pulse");
    check_count(5, "T5");

    -- T6: one frame at 19200 baud
    -- Does: selection '1' at 5641895 ns. baud_gen uses it from its next
    -- baud tick. x"57" is sent, its start is read at 5654884 ns, at the
    -- same rising edge as a baud tick.
    -- Expects: the frame of T2 with half the bit time, 6512 clock
    -- periods. Start bit after 5654892 ns. The line changes after
    -- 5706988, 5863276, 5915372, 5967468, 6019564 and 6071660 ns. Stop
    -- bit after 6123756 ns. Pulse after 6175844 ns. Count 6.
    -- Why: requirement U08: the transmitter sends at the selected baud
    -- rate. uart_tx counts 16 baud ticks per bit, so the bit time follows
    -- the baud ticks.
    -- Finds: none of the 53 faults in uart_tx, it never reads the
    -- selection. It finds faults of baud_gen at 19200 baud: 9600 loaded
    -- in both branches; 19200 load without - 1; package 406 or 408.
    WAIT FOR clk_period_c / 4; -- rising edge at 5641892 ns, now 5641895 ns
    rate_select_s <= '1';
    wait_edges(1626 - margin_c); -- rising edge at 5654876 ns, now 5654877 ns
    send_byte(x"57"); -- rising edge at 5654876 ns, '1' at 5654879 ns
    -- rising edge at 5654884 ns, check at 5654885 ns
    check_edges(1, '1', '0', "T6: before the start bit");
    -- rising edge at 5654892 ns, check at 5654893 ns
    check_edges(1, '0', '0', "T6: start bit");
    -- rising edges 5654900 to 5654924 ns, checks 5654901 to 5654925 ns
    check_edges(1 + margin_c, '0', '0', "T6: after the start bit");
    -- rising edge at 5706972 ns, now 5706973 ns
    wait_edges(bit_time_19200_tb_c - 3 - margin_c);
    -- rising edge at 5706980 ns, check at 5706981 ns
    check_edges(1, '0', '0', "T6: before bit 0");
    -- rising edge at 5706988 ns, check at 5706989 ns
    check_edges(1, '1', '0', "T6: bit 0");
    -- rising edges 5706996 to 5707020 ns, checks 5706997 to 5707021 ns
    check_edges(1 + margin_c, '1', '0', "T6: after bit 0");
    -- rising edge at 5863260 ns, now 5863261 ns
    wait_edges(3 * bit_time_19200_tb_c - 3 - margin_c);
    -- rising edge at 5863268 ns, check at 5863269 ns
    check_edges(1, '1', '0', "T6: before bit 3");
    -- rising edge at 5863276 ns, check at 5863277 ns
    check_edges(1, '0', '0', "T6: bit 3");
    -- rising edges 5863284 to 5863308 ns, checks 5863285 to 5863309 ns
    check_edges(1 + margin_c, '0', '0', "T6: after bit 3");
    -- rising edge at 5915356 ns, now 5915357 ns
    wait_edges(bit_time_19200_tb_c - 3 - margin_c);
    -- rising edge at 5915364 ns, check at 5915365 ns
    check_edges(1, '0', '0', "T6: before bit 4");
    -- rising edge at 5915372 ns, check at 5915373 ns
    check_edges(1, '1', '0', "T6: bit 4");
    -- rising edges 5915380 to 5915404 ns, checks 5915381 to 5915405 ns
    check_edges(1 + margin_c, '1', '0', "T6: after bit 4");
    -- rising edge at 5967452 ns, now 5967453 ns
    wait_edges(bit_time_19200_tb_c - 3 - margin_c);
    -- rising edge at 5967460 ns, check at 5967461 ns
    check_edges(1, '1', '0', "T6: before bit 5");
    -- rising edge at 5967468 ns, check at 5967469 ns
    check_edges(1, '0', '0', "T6: bit 5");
    -- rising edges 5967476 to 5967500 ns, checks 5967477 to 5967501 ns
    check_edges(1 + margin_c, '0', '0', "T6: after bit 5");
    -- rising edge at 6019548 ns, now 6019549 ns
    wait_edges(bit_time_19200_tb_c - 3 - margin_c);
    -- rising edge at 6019556 ns, check at 6019557 ns
    check_edges(1, '0', '0', "T6: before bit 6");
    -- rising edge at 6019564 ns, check at 6019565 ns
    check_edges(1, '1', '0', "T6: bit 6");
    -- rising edges 6019572 to 6019596 ns, checks 6019573 to 6019597 ns
    check_edges(1 + margin_c, '1', '0', "T6: after bit 6");
    -- rising edge at 6071644 ns, now 6071645 ns
    wait_edges(bit_time_19200_tb_c - 3 - margin_c);
    -- rising edge at 6071652 ns, check at 6071653 ns
    check_edges(1, '1', '0', "T6: before bit 7");
    -- rising edge at 6071660 ns, check at 6071661 ns
    check_edges(1, '0', '0', "T6: bit 7");
    -- rising edges 6071668 to 6071692 ns, checks 6071669 to 6071693 ns
    check_edges(1 + margin_c, '0', '0', "T6: after bit 7");
    -- rising edge at 6123740 ns, now 6123741 ns
    wait_edges(bit_time_19200_tb_c - 3 - margin_c);
    -- rising edge at 6123748 ns, check at 6123749 ns
    check_edges(1, '0', '0', "T6: before the stop bit");
    -- rising edge at 6123756 ns, check at 6123757 ns
    check_edges(1, '1', '0', "T6: stop bit");
    -- rising edges 6123764 to 6123788 ns, checks 6123765 to 6123789 ns
    check_edges(1 + margin_c, '1', '0', "T6: after the stop bit");
    -- rising edge at 6175828 ns, now 6175829 ns
    wait_edges(bit_time_19200_tb_c - 4 - margin_c);
    -- rising edge at 6175836 ns, check at 6175837 ns
    check_edges(1, '1', '0', "T6: before the pulse");
    -- rising edge at 6175844 ns, check at 6175845 ns
    check_edges(1, '1', '1', "T6: pulse");
    -- rising edges 6175852 to 6175876 ns, checks 6175853 to 6175877 ns
    check_edges(1 + margin_c, '1', '0', "T6: after the pulse");
    check_count(6, "T6");

    -- Result, still at 6175877 ns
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

END tb_uart_tx_a;