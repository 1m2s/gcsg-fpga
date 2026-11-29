--! @file  tb_uart_rx.vhd
--! @brief  Self-checking testbench of the UART receiver
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;
LIBRARY work;
  USE work.gcsg_pkg.ALL;

--! @brief Testbench has no ports
ENTITY tb_uart_rx_e IS
END tb_uart_rx_e;

--! @brief Clock, stimulus, pulse counter and checks for uart_rx_e
ARCHITECTURE tb_uart_rx_a OF tb_uart_rx_e IS

  CONSTANT clk_period_c : time := 8 ns; --! 125 MHz
  CONSTANT settle_c : time := 1 ns; --! wait before a check
  --! expected clock periods of one bit at 9600 baud: 16 baud ticks of 814
  CONSTANT bit_time_9600_tb_c : positive := 13024;
  --! expected clock periods of one bit at 19200 baud: 16 baud ticks of 407
  CONSTANT bit_time_19200_tb_c : positive := 6512;
  --! clock periods of one bit of a PC that is 2 % too fast: 9792 baud
  CONSTANT bit_time_fast_tb_c : positive := 12765;
  CONSTANT margin_c : positive := 3; --! extra rising edges after an event

  SIGNAL clk_s : std_logic := '0'; --! clock
  SIGNAL rst_s : std_logic := '1'; --! reset
  SIGNAL rate_select_s : std_logic := '0'; --! wire for baud_select_i
  SIGNAL baud_pulse_s : std_logic; --! baud tick, from baud_gen to the dut
  SIGNAL serial_line_s : std_logic := '1'; --! wire for rx_line_i
  SIGNAL received_byte_s : uart_byte_t; --! wire for rx_data_o
  SIGNAL valid_pulse_s : std_logic; --! wire for rx_valid_o
  SIGNAL valid_count_s : natural := 0; --! valid pulses since 0 ns
  SIGNAL sim_end_s : std_logic := '0'; --! stops the clock

BEGIN

  -- The wires are not named like signals inside the dut: rx_valid_s
  -- and shift_register_s are names in uart_rx.

  --! @brief The real baud generator gives the baud tick to the DUT
  baud : baud_gen_e
    PORT MAP(
      clk_i => clk_s,
      rst_i => rst_s,
      baud_select_i => rate_select_s,
      baud_tick_o => baud_pulse_s
    );

  --! @brief Puts the DUT into the tb, it has no generics
  dut : uart_rx_e
    PORT MAP(
      clk_i => clk_s,
      rst_i => rst_s,
      baud_tick_i => baud_pulse_s,
      rx_line_i => serial_line_s,
      rx_data_o => received_byte_s,
      rx_valid_o => valid_pulse_s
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

  --! @brief Counts the rising edges at which rx_valid_o is read as '1'
  count_p : PROCESS(clk_s)
  BEGIN
    IF (clk_s'event AND clk_s = '1') THEN
      IF (valid_pulse_s = '1') THEN
        valid_count_s <= valid_count_s + 1;
      END IF;
    END IF;
  END PROCESS count_p;

  --! @brief Sends the frames and checks the byte and the valid pulse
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

    --! @brief Checks the two outputs, one check per output
    PROCEDURE check_outputs (byte_i : IN uart_byte_t;
      valid_i : IN std_logic; msg_i : IN string) IS
    BEGIN
      check(received_byte_s = byte_i, msg_i & ": rx_data_o");
      check(valid_pulse_s = valid_i, msg_i & ": rx_valid_o");
    END PROCEDURE check_outputs;

    --! @brief Checks the two outputs after each of n_i rising edges
    PROCEDURE check_edges (n_i : IN positive; byte_i : IN uart_byte_t;
      valid_i : IN std_logic; msg_i : IN string) IS
    BEGIN
      FOR i IN 1 TO n_i LOOP
        WAIT UNTIL clk_s = '1';
        WAIT FOR settle_c;
        check_outputs(byte_i, valid_i, msg_i);
      END LOOP;
    END PROCEDURE check_edges;

    --! @brief Checks the number of valid pulses since 0 ns
    PROCEDURE check_count (count_i : IN natural; msg_i : IN string) IS
    BEGIN
      check(valid_count_s = count_i, msg_i & ": valid pulses");
    END PROCEDURE check_count;

    --! @brief Waits for n_i rising edges and settle_c, without a check
    PROCEDURE wait_edges (n_i : IN positive) IS
    BEGIN
      FOR i IN 1 TO n_i LOOP
        WAIT UNTIL clk_s = '1';
      END LOOP;
      WAIT FOR settle_c;
    END PROCEDURE wait_edges;

    --! @brief Puts one frame on the line: the start bit, the 8 data bits
    --! of byte_i with bit 0 first, then stop_i. The start bit begins 2 ns
    --! after the call. One bit is bit_time_i clock periods long.
    --! The procedure returns at once, the line changes later by itself.
    PROCEDURE send_frame (byte_i : IN uart_byte_t; stop_i : IN std_logic;
      bit_time_i : IN positive) IS
    BEGIN
      WAIT FOR clk_period_c / 4;
      serial_line_s <= '0',
        byte_i(0) AFTER 1 * bit_time_i * clk_period_c,
        byte_i(1) AFTER 2 * bit_time_i * clk_period_c,
        byte_i(2) AFTER 3 * bit_time_i * clk_period_c,
        byte_i(3) AFTER 4 * bit_time_i * clk_period_c,
        byte_i(4) AFTER 5 * bit_time_i * clk_period_c,
        byte_i(5) AFTER 6 * bit_time_i * clk_period_c,
        byte_i(6) AFTER 7 * bit_time_i * clk_period_c,
        byte_i(7) AFTER 8 * bit_time_i * clk_period_c,
        stop_i AFTER 9 * bit_time_i * clk_period_c;
    END PROCEDURE send_frame;

  BEGIN

    -- Times are for clk_period_c = 8 ns and margin_c = 3.
    -- Rising edges: 4, 12, 20, ... ns. A check is 1 ns after its edge.
    -- The line changes 3 ns after a rising edge and is read at the next
    -- one, 5 ns later. One bit on the line is a whole number of clock
    -- periods.
    -- The baud tick comes from the real baud_gen: every 814 clock periods
    -- at 9600 baud, every 407 at 19200 baud. One bit is 16 baud ticks.
    -- "After the rising edge at x": the output has the new value from this
    -- edge on.
    -- The dut reads each bit in its middle and gives the pulse in the
    -- middle of the stop bit. The pulse comes 9.5 bit times after the
    -- rising edge before the start bit, if a baud tick is read one rising
    -- edge earlier (T2, T6, T7). The start bit can begin at any place
    -- between two baud ticks. Then the pulse is up to 4 clock periods later
    -- (T3) or up to 809 earlier (T4, T5).
    -- So the wait from a start bit to the window at the pulse is 9.5 bit
    -- times - 2 in T2, T6 and T7. It is 4 more in T3 and 809 less in T4 and
    -- T5.
    -- rx_data_o is the shift register of the dut. It changes at each data
    -- bit that is read. The byte is promised from the pulse until the next
    -- frame reads its first data bit.
    -- The pulse is checked at the rising edge before it, at the pulse and
    -- at 1 + margin_c rising edges after it. Each of these rising edges
    -- checks both outputs.
    -- The stretches between two events are not checked edge by edge. A
    -- pulse at a wrong place is found by the count.
    -- The count runs from 0 ns. A reset does not clear it.
    -- A new frame begins only after the stop bit of the frame before it has
    -- ended on the line.
    -- Time comments: first the rising edge, then the action.

    -- T1: reset
    -- Does: reset is on from 0 ns to 23 ns. The line is '1'.
    -- Expects: rx_data_o is x"00" and there is no pulse at the rising edges
    -- 4, 12 and 20 ns.
    -- Why: every later test starts from this known state.
    -- Finds: shift_register_p without reset; register reset to all '1';
    -- rx_valid_s reset to '1'.
    -- rising edges 4 to 20 ns, checks 5 to 21 ns
    check_edges(3, x"00", '0', "T1: during the reset");
    WAIT FOR clk_period_c / 4; -- rising edge at 20 ns, now 23 ns
    rst_s <= '0';

    -- T2: one frame at 9600 baud
    -- Does: x"57" comes on the line, one bit is 13024 clock periods. The
    -- start bit begins at 13071 ns. This is the line of tb_uart_tx T2: a
    -- baud tick is read at 13060 ns.
    -- Expects: pulse after 1002892 ns for one clock period. That is 123728
    -- clock periods (9.5 bit times) after the rising edge at 13068 ns, in
    -- the middle of the stop bit. rx_data_o is x"57" before, at and after
    -- the pulse. Count 1.
    -- Why: this is the basic job of the block (U01 to U04). The byte is in
    -- the shift register one bit time before the pulse. The pulse says that
    -- the stop bit was '1' (UR9, UR10).
    -- Finds: 7 data bits; bit 7 first; bit time 15 baud ticks; half a bit
    -- of 7 or 9 baud ticks; stop bit check inverted; no pulse; pulse one
    -- clock period early; pulse two clock periods long; register cleared
    -- after the pulse.
    wait_edges(1631); -- rising edge at 13068 ns, now 13069 ns
    -- rising edge at 13068 ns, '0' at 13071 ns
    send_frame(x"57", '1', bit_time_9600_tb_c);
    -- rising edge at 1002876 ns, now 1002877 ns
    wait_edges(19 * bit_time_9600_tb_c / 2 - 2);
    -- rising edge at 1002884 ns, check at 1002885 ns
    check_edges(1, x"57", '0', "T2: before the pulse");
    -- rising edge at 1002892 ns, check at 1002893 ns
    check_edges(1, x"57", '1', "T2: the pulse");
    -- rising edges 1002900 to 1002924 ns, checks 1002901 to 1002925 ns
    check_edges(1 + margin_c, x"57", '0', "T2: after the pulse");
    check_count(1, "T2");

    -- T3: two frames back to back, the PC is 2 % too fast
    -- Does: one bit is 12765 clock periods (9792 baud). x"A8" begins at
    -- 1061471 ns. x"57" begins at 2082671 ns, right after the stop bit of
    -- x"A8". A baud tick is read at 1061492 ns, the rising edge at which
    -- the dut goes to start_st. It is not counted, so the dut reads as late
    -- as it can.
    -- Expects: first pulse after 2051324 ns with x"A8". The next start bit
    -- begins 3918 clock periods later. rx_data_o stays x"A8" until bit 0 of
    -- the next frame is read after 2233652 ns, then it is x"D4". Second
    -- pulse after 3067196 ns with x"57". Count 3.
    -- Why: the professor, 23 Nov: the PC sends byte after byte, so the
    -- pulse must not come at the end of the stop bit. A PC that is too fast
    -- is the hard case, its stop bit ends early. The window at bit 0 shows
    -- how long the old byte can be read (UR10).
    -- Finds: not ready for a start bit after the pulse (valid_st goes to
    -- start_st); register cleared at the start bit; a baud tick at the
    -- rising edge where start_st begins is counted.
    wait_edges(7321 - margin_c); -- rising edge at 1061468 ns, now 1061469 ns
    -- rising edge at 1061468 ns, '0' at 1061471 ns
    send_frame(x"A8", '1', bit_time_fast_tb_c);
    -- rising edge at 2051308 ns, now 2051309 ns
    wait_edges(19 * bit_time_9600_tb_c / 2 + 2);
    -- rising edge at 2051316 ns, check at 2051317 ns
    check_edges(1, x"A8", '0', "T3: before the first pulse");
    -- rising edge at 2051324 ns, check at 2051325 ns
    check_edges(1, x"A8", '1', "T3: the first pulse");
    -- rising edges 2051332 to 2051356 ns, checks 2051333 to 2051357 ns
    check_edges(1 + margin_c, x"A8", '0', "T3: after the first pulse");
    -- rising edge at 2082668 ns, now 2082669 ns
    wait_edges(10 * bit_time_fast_tb_c - 19 * bit_time_9600_tb_c / 2
               - 5 - margin_c);
    -- rising edge at 2082668 ns, '0' at 2082671 ns
    send_frame(x"57", '1', bit_time_fast_tb_c);
    -- the middle of this start bit is read 5849 clock periods after the
    -- rising edge at 2082668 ns, bit 0 one bit time later
    -- rising edge at 2233636 ns, now 2233637 ns
    wait_edges(bit_time_9600_tb_c + 5847);
    -- rising edge at 2233644 ns, check at 2233645 ns
    check_edges(1, x"A8", '0', "T3: before bit 0");
    -- rising edge at 2233652 ns, check at 2233653 ns
    check_edges(1, x"D4", '0', "T3: bit 0");
    -- rising edges 2233660 to 2233684 ns, checks 2233661 to 2233685 ns
    check_edges(1 + margin_c, x"D4", '0', "T3: after bit 0");
    -- rising edge at 3067180 ns, now 3067181 ns
    wait_edges(8 * bit_time_9600_tb_c - 2 - margin_c);
    -- rising edge at 3067188 ns, check at 3067189 ns
    check_edges(1, x"57", '0', "T3: before the second pulse");
    -- rising edge at 3067196 ns, check at 3067197 ns
    check_edges(1, x"57", '1', "T3: the second pulse");
    -- rising edges 3067204 to 3067228 ns, checks 3067205 to 3067229 ns
    check_edges(1 + margin_c, x"57", '0', "T3: after the second pulse");
    check_count(3, "T3");

    -- T4: wrong stop bit
    -- Does: x"A8" comes with a stop bit '0', it begins at 3106231 ns. The
    -- line stays '0' until 4252343 ns: the stop bit and one more bit time.
    -- Then it is '1' for one bit time. Then x"57" comes, it begins at
    -- 4356535 ns. A baud tick is read at 3106260 ns, one rising edge after
    -- the dut went to start_st, so the dut reads as early as it can.
    -- Expects: no pulse at 4089580 ns, where it would come. rx_data_o is
    -- x"A8" there, the byte was read. Pulse after 5339884 ns with x"57".
    -- Count 4.
    -- Why: requirement U05 and decision UR7: a frame with a wrong stop bit
    -- is not given out. After it the dut waits for a new falling edge. The
    -- level '0' alone starts nothing (UR4).
    -- Finds: stop bit not checked; wrong stop bit stays in stop_st or goes
    -- to start_st; start on the level '0'; a falling edge in stop_st starts
    -- a frame.
    wait_edges(4878 - margin_c); -- rising edge at 3106228 ns, now 3106229 ns
    -- rising edge at 3106228 ns, '0' at 3106231 ns
    send_frame(x"A8", '0', bit_time_9600_tb_c);
    -- rising edge at 4089564 ns, now 4089565 ns
    wait_edges(19 * bit_time_9600_tb_c / 2 - 811);
    -- rising edge at 4089572 ns, check at 4089573 ns
    check_edges(1, x"A8", '0', "T4: before the stop bit is read");
    -- rising edge at 4089580 ns, check at 4089581 ns
    check_edges(1, x"A8", '0', "T4: no pulse");
    -- rising edges 4089588 to 4089612 ns, checks 4089589 to 4089613 ns
    check_edges(1 + margin_c, x"A8", '0', "T4: after no pulse");
    -- the line goes back to '1' 11 bit times after the start bit began
    -- rising edge at 4252340 ns, now 4252341 ns
    wait_edges(3 * bit_time_9600_tb_c / 2 + 808 - margin_c);
    WAIT FOR clk_period_c / 4; -- rising edge at 4252340 ns, now 4252343 ns
    serial_line_s <= '1';
    wait_edges(bit_time_9600_tb_c); -- rising edge at 4356532 ns, now 4356533 ns
    -- rising edge at 4356532 ns, '0' at 4356535 ns
    send_frame(x"57", '1', bit_time_9600_tb_c);
    -- rising edge at 5339868 ns, now 5339869 ns
    wait_edges(19 * bit_time_9600_tb_c / 2 - 811);
    -- rising edge at 5339876 ns, check at 5339877 ns
    check_edges(1, x"57", '0', "T4: before the pulse");
    -- rising edge at 5339884 ns, check at 5339885 ns
    check_edges(1, x"57", '1', "T4: the pulse");
    -- rising edges 5339892 to 5339916 ns, checks 5339893 to 5339917 ns
    check_edges(1 + margin_c, x"57", '0', "T4: after the pulse");
    check_count(4, "T4");

    -- T5: a '0' that is too short for a start bit
    -- Does: the line is '0' for 5699 clock periods from 5398455 ns. Half a
    -- bit time later it is '0' for 5700 clock periods, from 5450551 ns.
    -- Both times the dut reads as early as it can, as in T4.
    -- Expects: the first '0' starts no frame. The second '0' is taken as a
    -- start bit. The line is '1' after it, so the frame is x"FF": pulse
    -- after 6433900 ns. Count 5.
    -- Why: decision UR6: the line is read again in the middle of the start
    -- bit. At the earliest this is 5702 clock periods after the rising edge
    -- before the '0' (7 baud ticks and 4 clock periods). A '0' of 5700
    -- clock periods is still seen there, a '0' of 5699 is not. That is
    -- 43.8 % of a bit time, not half a bit as in the specification.
    -- Finds: start bit not read again; glitch stays in start_st; middle of
    -- the start bit read from sync_ff_1_s or from line_prev_s.
    wait_edges(7320 - margin_c); -- rising edge at 5398452 ns, now 5398453 ns
    WAIT FOR clk_period_c / 4; -- rising edge at 5398452 ns, now 5398455 ns
    serial_line_s <= '0', '1' AFTER 5699 * clk_period_c;
    -- rising edge at 5450548 ns, now 5450549 ns
    wait_edges(bit_time_9600_tb_c / 2);
    WAIT FOR clk_period_c / 4; -- rising edge at 5450548 ns, now 5450551 ns
    serial_line_s <= '0', '1' AFTER 5700 * clk_period_c;
    -- rising edge at 6433884 ns, now 6433885 ns
    wait_edges(19 * bit_time_9600_tb_c / 2 - 811);
    -- rising edge at 6433892 ns, check at 6433893 ns
    check_edges(1, x"FF", '0', "T5: before the pulse");
    -- rising edge at 6433900 ns, check at 6433901 ns
    check_edges(1, x"FF", '1', "T5: the pulse");
    -- rising edges 6433908 to 6433932 ns, checks 6433909 to 6433933 ns
    check_edges(1 + margin_c, x"FF", '0', "T5: after the pulse");
    check_count(5, "T5");

    -- T6: reset in a frame
    -- Does: x"A8" begins at 6492511 ns. Reset on at 7334047 ns, in data
    -- bit 7 before it is read. The line is '1' there and stays '1' to the
    -- end of the frame. Reset off at 7334063 ns. Then x"57" comes, it
    -- begins at 7535959 ns.
    -- Expects: rx_data_o is x"51" before the reset: 7 bits of x"A8" and one
    -- bit of the old x"FF". x"00" and no pulse at 7334048 ns, before the
    -- next rising edge at 7334052 ns. No pulse of the broken frame. Pulse
    -- after 8525780 ns with x"57". Count 6.
    -- Why: the reset is an asynchronous reset (it works without a rising
    -- edge). It must also end the frame that runs. The reset comes while
    -- the line is '1': with the line at '0' the dut sees a falling edge
    -- after the reset and reads a wrong byte.
    -- Finds: state_p without reset; shift_register_p with a synchronous
    -- reset; rst_i not in the sensitivity list of shift_register_p.
    wait_edges(7325 - margin_c); -- rising edge at 6492508 ns, now 6492509 ns
    -- rising edge at 6492508 ns, '0' at 6492511 ns
    send_frame(x"A8", '1', bit_time_9600_tb_c);
    -- rising edge at 7334036 ns, now 7334037 ns
    wait_edges(8 * bit_time_9600_tb_c + 999);
    -- rising edge at 7334044 ns, check at 7334045 ns
    check_edges(1, x"51", '0', "T6: before the reset");
    WAIT FOR clk_period_c / 4; -- rising edge at 7334044 ns, now 7334047 ns
    rst_s <= '1';
    WAIT FOR settle_c; -- 7334048 ns, no rising edge since the reset
    check_outputs(x"00", '0', "T6: reset not at once");
    wait_edges(2); -- rising edge at 7334060 ns, now 7334061 ns
    WAIT FOR clk_period_c / 4; -- rising edge at 7334060 ns, now 7334063 ns
    rst_s <= '0';
    -- the stop bit of the broken frame ends at 7534431 ns
    wait_edges(25237); -- rising edge at 7535956 ns, now 7535957 ns
    -- rising edge at 7535956 ns, '0' at 7535959 ns
    send_frame(x"57", '1', bit_time_9600_tb_c);
    -- rising edge at 8525764 ns, now 8525765 ns
    wait_edges(19 * bit_time_9600_tb_c / 2 - 2);
    -- rising edge at 8525772 ns, check at 8525773 ns
    check_edges(1, x"57", '0', "T6: before the pulse");
    -- rising edge at 8525780 ns, check at 8525781 ns
    check_edges(1, x"57", '1', "T6: the pulse");
    -- rising edges 8525788 to 8525812 ns, checks 8525789 to 8525813 ns
    check_edges(1 + margin_c, x"57", '0', "T6: after the pulse");
    check_count(6, "T6");

    -- T7: one frame at 19200 baud
    -- Does: selection '1' at 8525815 ns. baud_gen uses it from its next
    -- baud tick. x"A8" comes with 6512 clock periods per bit, it begins at
    -- 8577879 ns. A baud tick is read at 8577868 ns, as in T2.
    -- Expects: the timing of T2 with half the bit time: pulse after
    -- 9072788 ns, 61864 clock periods (9.5 bit times) after the rising edge
    -- at 8577876 ns. rx_data_o is x"A8". Count 7.
    -- Why: requirement U01: the receiver works at the selected baud rate.
    -- uart_rx counts baud ticks, so its timing follows baud_gen.
    -- Finds: none of the faults in uart_rx, it never reads the selection.
    -- It finds faults of baud_gen at 19200 baud: 9600 loaded in both
    -- branches; 19200 load without - 1; package 406 or 408.
    WAIT FOR clk_period_c / 4; -- rising edge at 8525812 ns, now 8525815 ns
    rate_select_s <= '1';
    wait_edges(6511 - margin_c); -- rising edge at 8577876 ns, now 8577877 ns
    -- rising edge at 8577876 ns, '0' at 8577879 ns
    send_frame(x"A8", '1', bit_time_19200_tb_c);
    -- rising edge at 9072772 ns, now 9072773 ns
    wait_edges(19 * bit_time_19200_tb_c / 2 - 2);
    -- rising edge at 9072780 ns, check at 9072781 ns
    check_edges(1, x"A8", '0', "T7: before the pulse");
    -- rising edge at 9072788 ns, check at 9072789 ns
    check_edges(1, x"A8", '1', "T7: the pulse");
    -- rising edges 9072796 to 9072820 ns, checks 9072797 to 9072821 ns
    check_edges(1 + margin_c, x"A8", '0', "T7: after the pulse");
    check_count(7, "T7");

    -- Result, still at 9072821 ns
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

END tb_uart_rx_a;