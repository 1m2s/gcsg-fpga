--! @file  tb_tx_seq.vhd
--! @brief  Self-checking testbench of the TX sequencer
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;
  USE ieee.numeric_std.ALL;
LIBRARY work;
  USE work.gcsg_pkg.ALL;

--! @brief Testbench has no ports
ENTITY tb_tx_seq_e IS
END tb_tx_seq_e;

--! @brief Clock, stimulus, pulse counters and checks for tx_seq_e
ARCHITECTURE tb_tx_seq_a OF tb_tx_seq_e IS

  CONSTANT clk_period_c : time := 8 ns; --! 125 MHz
  CONSTANT settle_c : time := 1 ns; --! wait before a check
  CONSTANT error_none_tb_c : error_code_t := "000"; --! given: no error
  CONSTANT error_e6_tb_c : error_code_t := "110"; --! given: code of E6
  --
  --! rising edges from the one that reads a start pulse to the one that
  --! reads its done pulse, 130241 with the real uart_top at 9600 baud
  CONSTANT byte_time_c : positive := 4;
  CONSTANT margin_c : positive := 3; --! extra rising edges after an event

  SIGNAL clk_s : std_logic := '0'; --! clock
  SIGNAL rst_s : std_logic := '1'; --! reset
  --
  --! wire for period_i
  SIGNAL period_value_s : period_t := (OTHERS => '0');
  SIGNAL valid_pulse_s : std_logic := '0'; --! wire for per_valid_i
  SIGNAL timeout_pulse_s : std_logic := '0'; --! wire for timeout_i
  SIGNAL reply_waiting_s : std_logic := '0'; --! wire for reply_request_i
  SIGNAL reply_is_write_s : std_logic := '1'; --! wire for reply_write_i
  --
  --! wire for reply_addr_i
  SIGNAL reply_address_s : reg_addr_t := (OTHERS => '1');
  --! wire for reply_data_i
  SIGNAL reply_value_s : reg_data_t := (OTHERS => '1');
  --! wire for reply_error_i
  SIGNAL reply_code_s : error_code_t := (OTHERS => '1');
  SIGNAL done_pulse_s : std_logic := '0'; --! wire for tx_done_i
  SIGNAL ack_pulse_s : std_logic; --! wire for reply_ack_o
  SIGNAL data_byte_s : uart_byte_t; --! wire for tx_data_o
  SIGNAL start_pulse_s : std_logic; --! wire for tx_start_o
  SIGNAL start_count_s : natural := 0; --! start pulses since 0 ns
  SIGNAL ack_count_s : natural := 0; --! acknowledge pulses since 0 ns
  SIGNAL sim_end_s : std_logic := '0'; --! stops the clock

BEGIN

  -- The wires are not named like signals inside the dut: tx_start_s,
  -- reply_ack_s, tx_data_s, period_pending_s and timeout_pending_s are
  -- names in tx_seq.

  --! @brief Puts the DUT into the tb, it has no generics
  dut : tx_seq_e
    PORT MAP(
      clk_i => clk_s,
      rst_i => rst_s,
      period_i => period_value_s,
      per_valid_i => valid_pulse_s,
      timeout_i => timeout_pulse_s,
      reply_request_i => reply_waiting_s,
      reply_write_i => reply_is_write_s,
      reply_addr_i => reply_address_s,
      reply_data_i => reply_value_s,
      reply_error_i => reply_code_s,
      tx_done_i => done_pulse_s,
      reply_ack_o => ack_pulse_s,
      tx_data_o => data_byte_s,
      tx_start_o => start_pulse_s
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

  --! @brief Counts the rising edges at which tx_start_o is read as '1',
  --! and the rising edges at which reply_ack_o is read as '1'
  count_p : PROCESS(clk_s)
  BEGIN
    IF (clk_s'event AND clk_s = '1') THEN
      IF (start_pulse_s = '1') THEN
        start_count_s <= start_count_s + 1;
      END IF;
      IF (ack_pulse_s = '1') THEN
        ack_count_s <= ack_count_s + 1;
      END IF;
    END IF;
  END PROCESS count_p;

  --! @brief Gives the events, takes the characters and checks the outputs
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

    --! @brief Checks the two outputs of the FSM, one check per output
    PROCEDURE check_outputs (start_i : IN std_logic;
      ack_i : IN std_logic; msg_i : IN string) IS
    BEGIN
      check(start_pulse_s = start_i, msg_i & ": tx_start_o");
      check(ack_pulse_s = ack_i, msg_i & ": reply_ack_o");
    END PROCEDURE check_outputs;

    --! @brief Does these two checks after each of n_i rising edges
    PROCEDURE check_edges (n_i : IN positive; start_i : IN std_logic;
      ack_i : IN std_logic; msg_i : IN string) IS
    BEGIN
      FOR i IN 1 TO n_i LOOP
        WAIT UNTIL clk_s = '1';
        WAIT FOR settle_c;
        check_outputs(start_i, ack_i, msg_i);
      END LOOP;
    END PROCEDURE check_edges;

    --! @brief Checks a start pulse and its byte: tx_start_o is '1' and
    --! tx_data_o is char_i. Two checks.
    PROCEDURE check_char (char_i : IN character; msg_i : IN string) IS
    BEGIN
      check(start_pulse_s = '1', msg_i & ": tx_start_o");
      -- the number of the character in the ASCII table, as 8 bits
      check(data_byte_s = std_logic_vector(
              to_unsigned(character'pos(char_i), uart_data_bits_c)),
            msg_i & ": tx_data_o");
    END PROCEDURE check_char;

    --! @brief Checks the two counts since 0 ns, one check per count
    PROCEDURE check_count (start_count_i : IN natural;
      ack_count_i : IN natural; msg_i : IN string) IS
    BEGIN
      check(start_count_s = start_count_i, msg_i & ": start pulses");
      check(ack_count_s = ack_count_i, msg_i & ": acknowledge pulses");
    END PROCEDURE check_count;

    --! @brief Waits for n_i rising edges and settle_c, without a check
    PROCEDURE wait_edges (n_i : IN positive) IS
    BEGIN
      FOR i IN 1 TO n_i LOOP
        WAIT UNTIL clk_s = '1';
      END LOOP;
      WAIT FOR settle_c;
    END PROCEDURE wait_edges;

    --! @brief Plays per_meas: puts value_i on period_i and sets
    --! per_valid_i to '1' for one clock period, both at once
    PROCEDURE send_period (value_i : IN period_t) IS
    BEGIN
      period_value_s <= value_i;
      valid_pulse_s <= '1', '0' AFTER clk_period_c;
    END PROCEDURE send_period;

    --! @brief Plays per_meas: sets timeout_i to '1' for one clock period,
    --! at once
    PROCEDURE send_timeout IS
    BEGIN
      timeout_pulse_s <= '1', '0' AFTER clk_period_c;
    END PROCEDURE send_timeout;

    --! @brief Plays cmd_dec: puts a reply on the four reply inputs and sets
    --! reply_request_i to '1', all at once. They stay until clear_reply.
    PROCEDURE send_reply (write_i : IN std_logic;
      address_i : IN reg_addr_t; value_i : IN reg_data_t;
      code_i : IN error_code_t) IS
    BEGIN
      reply_is_write_s <= write_i;
      reply_address_s <= address_i;
      reply_value_s <= value_i;
      reply_code_s <= code_i;
      reply_waiting_s <= '1';
    END PROCEDURE send_reply;

    --! @brief Plays cmd_dec after the acknowledge: reply_request_i '0' and
    --! the four reply inputs all '1', at once
    PROCEDURE clear_reply IS
    BEGIN
      reply_waiting_s <= '0';
      reply_is_write_s <= '1';
      reply_address_s <= (OTHERS => '1');
      reply_value_s <= (OTHERS => '1');
      reply_code_s <= (OTHERS => '1');
    END PROCEDURE clear_reply;

    --! @brief Plays uart_top for the characters of text_i. For each one:
    --! waits for the next rising edge, checks the start pulse and its
    --! byte, and gives tx_done_i for one clock period, read byte_time_c
    --! rising edges after the one that reads the start pulse. The first
    --! start pulse is expected after the next rising edge. The procedure
    --! ends when the last done pulse is '1', 5 ns before the rising edge
    --! that reads it.
    PROCEDURE take_text (text_i : IN string; msg_i : IN string) IS
    BEGIN
      FOR i IN text_i'range LOOP
        wait_edges(1);
        check_char(text_i(i), msg_i & ": character " & integer'image(i));
        wait_edges(byte_time_c);
        WAIT FOR clk_period_c / 4;
        done_pulse_s <= '1', '0' AFTER clk_period_c;
      END LOOP;
    END PROCEDURE take_text;

  BEGIN

    -- Times are for clk_period_c = 8 ns, byte_time_c = 4 and
    -- margin_c = 3.
    -- Rising edges: 4, 12, 20, ... ns. A check is 1 ns after its edge.
    -- The testbench plays the three neighbours of tx_seq. send_period and
    -- send_timeout are per_meas, send_reply and clear_reply are cmd_dec,
    -- take_text is uart_top. There is no baud timing: in the design one
    -- byte takes 130241 clock periods at 9600 baud, here byte_time_c.
    -- An input changes 3 ns after a rising edge and is read at the next
    -- one, 5 ns later.
    -- E = the rising edge that reads a pulse or a request. A pulse sets
    -- its flag at E, its message starts after E + 1. A request has no
    -- flag, its reply starts after E.
    -- "Starts after x": tx_start_o is '1' from the rising edge x on.
    -- uart_top reads it at x + 1 and its done pulse byte_time_c rising
    -- edges later, at D. The next start pulse is '1' after D, so the
    -- start pulses are byte_time_c + 1 clock periods (40 ns) apart.
    -- After the last done pulse of a message, at D, tx_seq goes to
    -- idle_st, or to ack_st after a reply. cmd_dec reads the acknowledge
    -- at D + 1 and takes its request back 3 ns later. tx_seq reads the
    -- request again at D + 2.
    -- take_text checks each start pulse and its byte 1 ns after the
    -- rising edge after which the start pulse is '1'. tx_data_o is
    -- checked only there: uart_top reads it only with tx_start_o.
    -- Messages are text, as in the specification. CR and LF are the names
    -- of x"0D" and x"0A" in the type character.
    -- Without a request the four reply inputs are all '1': cmd_dec holds
    -- a reply only until the acknowledge.
    -- The rising edges between two start pulses have no check. The counts
    -- guard them: count_p counts every clock period with a start pulse
    -- and every clock period with an acknowledge, from 0 ns on. A reset
    -- does not clear the counts.
    -- Time comments: first the rising edge, then the action.

    -- T1: reset
    -- Does: reset is on from 0 ns to 23 ns. Nothing is given.
    -- Expects: no start pulse and no acknowledge at the rising edges 4,
    -- 12 and 20 ns.
    -- Why: every later test starts from this known state. An output that
    -- is not joined is 'U' here.
    -- Finds: the reset state start_st or ack_st; tx_start_o or
    -- reply_ack_o not driven; a start pulse or an acknowledge in idle_st.
    -- rising edges 4 to 20 ns, checks 5 to 21 ns
    check_edges(3, '0', '0', "T1: during the reset");
    WAIT FOR clk_period_c / 4; -- rising edge at 20 ns, now 23 ns
    rst_s <= '0';

    -- T2: message P
    -- Does: a period pulse with x"1503274" is read at E = 36 ns. A second
    -- pulse with the same value is read at 44 ns, the rising edge that
    -- takes the message.
    -- Expects: P1503274 CR LF twice, the first start pulse after 44 ns,
    -- the first one of the second P after 452 ns. 20 start pulses, 0
    -- acknowledges.
    -- Why: this is the basic job of the block (P06). The 7 digits are all
    -- different, so each place shows where its digit comes from. The
    -- flag is cleared at the rising edge that takes its message. A pulse
    -- at this rising edge must win over the clear, as the specification
    -- says: the second P is this pulse.
    -- Finds: digits in the wrong order or one place off; the highest
    -- digit missing; CR and LF swapped or LF missing; a start pulse
    -- without a done pulse; the counter not held at 0; the clear of the
    -- flag before the set, or a clear at a start pulse of P; an
    -- acknowledge after every message; a wrong code of P, CR, LF or 0 in
    -- the package.
    wait_edges(1); -- rising edge at 28 ns, now 29 ns
    WAIT FOR clk_period_c / 4; -- rising edge at 28 ns, now 31 ns
    send_period(x"1503274"); -- read at the rising edge 36 ns (E)
    wait_edges(1); -- rising edge at 36 ns, now 37 ns
    WAIT FOR clk_period_c / 4; -- rising edge at 36 ns, now 39 ns
    send_period(x"1503274"); -- read at the rising edge 44 ns
    -- rising edges 44 to 404 ns: start pulses, checks 45 to 405 ns
    -- rising edge at 436 ns, last done pulse at 439 ns
    take_text("P1503274" & CR & LF, "T2: first P");
    wait_edges(1); -- rising edge at 444 ns, now 445 ns: idle_st
    -- rising edges 452 to 812 ns: start pulses, checks 453 to 813 ns
    -- rising edge at 844 ns, last done pulse at 847 ns
    take_text("P1503274" & CR & LF, "T2: second P");
    -- rising edge at 852 ns, check at 853 ns
    check_edges(1, '0', '0', "T2: end of the message");
    check_count(20, 0, "T2");

    -- T3: reply to a read
    -- Does: a reply to a read with the address x"09", the value x"AF"
    -- and no error is given, the request is read at E = 860 ns.
    -- Expects: R09AF CR LF, the first start pulse after 860 ns, one clock
    -- period earlier than after a pulse. The acknowledge after 1140 ns,
    -- the rising edge that reads the last done pulse, for one clock
    -- period. No start pulse when tx_seq reads the request again at
    -- 1156 ns. 27 start pulses, 1 acknowledge.
    -- Why: the reply to a command (C08). 0, 9, A and F are the ends of
    -- the two ranges of the converter (V03): 0 to 9 become x"30" to
    -- x"39", A to F become x"41" to x"46". The address comes before the
    -- value, the high digit first. The acknowledge comes after the last
    -- character: cmd_dec holds the reply until then.
    -- Finds: the limit between 9 and A one off; A to F without the
    -- subtraction, or with the high bits of 0; W and R swapped; the value
    -- before the address; no acknowledge, or an acknowledge that stays;
    -- the reply taken twice; a wrong code of R or A in the package.
    WAIT FOR clk_period_c / 4; -- rising edge at 852 ns, now 855 ns
    -- read at the rising edge 860 ns (E)
    send_reply('0', x"09", x"AF", error_none_tb_c);
    -- rising edges 860 to 1100 ns: start pulses, checks 861 to 1101 ns
    -- rising edge at 1132 ns, last done pulse at 1135 ns
    take_text("R09AF" & CR & LF, "T3: R");
    -- rising edge at 1140 ns, check at 1141 ns
    check_edges(1, '0', '1', "T3: acknowledge");
    wait_edges(1); -- rising edge at 1148 ns, now 1149 ns
    WAIT FOR clk_period_c / 4; -- rising edge at 1148 ns, now 1151 ns
    clear_reply;
    -- rising edge at 1156 ns, check at 1157 ns
    check_edges(1, '0', '0', "T3: after the acknowledge");
    check_count(27, 1, "T3");

    -- T4: reply with an error
    -- Does: a reply to a read with the error code 6 is given, the
    -- request is read at E = 1164 ns. Address and value are x"5A", the
    -- reply E does not use them.
    -- Expects: E6 CR LF, the first start pulse after 1164 ns, the
    -- acknowledge after 1324 ns. No start pulse at 1340 ns. 31 start
    -- pulses, 2 acknowledges.
    -- Why: a rejected command gets the reply E with one digit, the error
    -- code (C08). E comes right after R09AF: the code fills only bits 2
    -- to 0 of the digit, bit 3 must be '0' and not the bit of the F
    -- before it.
    -- Finds: E with two digits; E chosen by reply_write_i; the code one
    -- bit too high; the default of message_digits_s taken out; a wrong
    -- code of E in the package.
    WAIT FOR clk_period_c / 4; -- rising edge at 1156 ns, now 1159 ns
    -- read at the rising edge 1164 ns (E)
    send_reply('0', x"5A", x"5A", error_e6_tb_c);
    -- rising edges 1164 to 1284 ns: start pulses, checks 1165 to 1285 ns
    -- rising edge at 1316 ns, last done pulse at 1319 ns
    take_text("E6" & CR & LF, "T4: E");
    -- rising edge at 1324 ns, check at 1325 ns
    check_edges(1, '0', '1', "T4: acknowledge");
    wait_edges(1); -- rising edge at 1332 ns, now 1333 ns
    WAIT FOR clk_period_c / 4; -- rising edge at 1332 ns, now 1335 ns
    clear_reply;
    -- rising edge at 1340 ns, check at 1341 ns
    check_edges(1, '0', '0', "T4: after the acknowledge");
    check_count(31, 2, "T4");

    -- T5: message T, and events while it is sent
    -- Does: a timeout pulse is read at E = 1348 ns, a second one at
    -- 1356 ns, the rising edge that takes T. A reply to a write (address
    -- x"01", value x"0C") and a period pulse with x"2468013" are read
    -- together at 1396 ns, with the done pulse of the letter T.
    -- Expects: T CR LF. Then W010C CR LF with the acknowledge after
    -- 1764 ns, then T CR LF, then P2468013 CR LF. 54 start pulses, 3
    -- acknowledges.
    -- Why: the timeout message (P08). A message is never interrupted
    -- (U07): the request comes while T is sent, and its CR and LF follow.
    -- The reply, the second timeout and the period wait together in
    -- idle_st at 1484 ns, so the order shows the priority reply, timeout,
    -- period. The second timeout must not be lost when the reply is
    -- chosen, the period not when W and T are chosen (V13).
    -- Finds: the priority in a wrong order; a flag cleared in idle_st
    -- although its message is not chosen; the clear of the timeout flag
    -- before the set, or a clear at a start pulse of T; T with a digit;
    -- the choice from a pulse without its flag; a wrong code of T or W
    -- in the package.
    WAIT FOR clk_period_c / 4; -- rising edge at 1340 ns, now 1343 ns
    send_timeout; -- read at the rising edge 1348 ns (E)
    wait_edges(1); -- rising edge at 1348 ns, now 1349 ns
    WAIT FOR clk_period_c / 4; -- rising edge at 1348 ns, now 1351 ns
    send_timeout; -- read at the rising edge 1356 ns
    -- rising edge at 1356 ns: start pulse, check at 1357 ns
    -- rising edge at 1388 ns, done pulse of T at 1391 ns
    take_text("T", "T5: first T");
    -- still 1391 ns, read at the rising edge 1396 ns
    send_reply('1', x"01", x"0C", error_none_tb_c);
    send_period(x"2468013");
    -- rising edges 1396 and 1436 ns: start pulses, checks 1397 and
    -- 1437 ns. Rising edge at 1468 ns, last done pulse at 1471 ns
    take_text(CR & LF, "T5: CR LF of the first T");
    wait_edges(1); -- rising edge at 1476 ns, now 1477 ns: idle_st
    -- rising edges 1484 to 1724 ns: start pulses, checks 1485 to 1725 ns
    -- rising edge at 1756 ns, last done pulse at 1759 ns
    take_text("W010C" & CR & LF, "T5: W");
    -- rising edge at 1764 ns, check at 1765 ns
    check_edges(1, '0', '1', "T5: acknowledge");
    wait_edges(1); -- rising edge at 1772 ns, now 1773 ns
    WAIT FOR clk_period_c / 4; -- rising edge at 1772 ns, now 1775 ns
    clear_reply;
    -- rising edges 1780 to 1860 ns: start pulses, checks 1781 to 1861 ns
    -- rising edge at 1892 ns, last done pulse at 1895 ns
    take_text("T" & CR & LF, "T5: second T");
    wait_edges(1); -- rising edge at 1900 ns, now 1901 ns: idle_st
    -- rising edges 1908 to 2268 ns: start pulses, checks 1909 to 2269 ns
    -- rising edge at 2300 ns, last done pulse at 2303 ns
    take_text("P2468013" & CR & LF, "T5: P");
    -- rising edge at 2308 ns, check at 2309 ns
    check_edges(1, '0', '0', "T5: end of the message");
    check_count(54, 3, "T5");

    -- T6: reset in a reply
    -- Does: a reply to a write (x"5A", x"A5"), a timeout pulse and a
    -- period pulse are read together at E = 2316 ns. W and 5 are sent.
    -- After the rising edge at 2396 ns the start pulse of A is '1'. Reset
    -- on at 2397 ns, off at 2399 ns: 2 ns, with no edge of the clock in
    -- between. cmd_dec takes its request back with the reset.
    -- Expects: at 2398 ns, 1 ns after the reset came on: no start pulse,
    -- no acknowledge. After the reset nothing is sent, the rising edges
    -- 2404 to 2428 ns: both flags are cleared. 56 start pulses, 3
    -- acknowledges.
    -- Why: a reply and two pulses in one clock period (V13): the reply
    -- is taken, the two flags wait. The reset is asynchronous, so the
    -- state and both flags must take it without an edge of the clock.
    -- Finds: no reset branch, a synchronous reset or rst_i not in the
    -- sensitivity list, for state_p, period_pending_p or
    -- timeout_pending_p.
    WAIT FOR clk_period_c / 4; -- rising edge at 2308 ns, now 2311 ns
    -- read at the rising edge 2316 ns (E)
    send_reply('1', x"5A", x"A5", error_none_tb_c);
    send_timeout;
    send_period(x"1503274");
    -- rising edges 2316 and 2356 ns: start pulses, checks 2317 and
    -- 2357 ns. Rising edge at 2388 ns, done pulse of 5 at 2391 ns
    take_text("W5", "T6: W");
    wait_edges(1); -- rising edge at 2396 ns, now 2397 ns
    rst_s <= '1'; -- still 2397 ns
    clear_reply;
    WAIT FOR settle_c; -- 2398 ns, no rising edge since the reset
    check_outputs('0', '0', "T6: reset not at once");
    WAIT FOR settle_c; -- 2399 ns, 1 ns before the falling edge
    rst_s <= '0';
    -- rising edges 2404 to 2428 ns, checks 2405 to 2429 ns
    check_edges(1 + margin_c, '0', '0', "T6: after the reset");
    check_count(56, 3, "T6");

    -- Result, still at 2429 ns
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

END tb_tx_seq_a;