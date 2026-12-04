--! @file  tb_uart_top.vhd
--! @brief  Self-checking testbench of the UART block
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;
LIBRARY work;
  USE work.gcsg_pkg.ALL;

--! @brief Testbench has no ports
ENTITY tb_uart_top_e IS
END tb_uart_top_e;

--! @brief Clock, stimulus, pulse counters and checks for uart_top_e
ARCHITECTURE tb_uart_top_a OF tb_uart_top_e IS

  CONSTANT clk_period_c : time := 8 ns; --! 125 MHz
  CONSTANT settle_c : time := 1 ns; --! wait before a check
  --
  --! expected clock periods between two baud ticks at 9600 baud
  CONSTANT baud_div_9600_tb_c : positive := 814;
  --! expected clock periods between two baud ticks at 19200 baud
  CONSTANT baud_div_19200_tb_c : positive := 407;
  --! expected clock periods of one bit at 9600 baud: 16 baud ticks of 814
  CONSTANT bit_time_9600_tb_c : positive := 13024;
  --! expected clock periods of one bit at 19200 baud: 16 baud ticks of 407
  CONSTANT bit_time_19200_tb_c : positive := 6512;
  CONSTANT margin_c : positive := 3; --! extra rising edges after an event

  SIGNAL clk_s : std_logic := '0'; --! clock
  SIGNAL rst_s : std_logic := '1'; --! reset
  SIGNAL rate_select_s : std_logic := '0'; --! wire for baud_select_i
  --
  --! wire for tx_data_i
  SIGNAL data_byte_s : uart_byte_t := (OTHERS => '0');
  SIGNAL start_pulse_s : std_logic := '0'; --! wire for tx_start_i
  --
  --! the line: tx_line_o of the dut goes back into its rx_line_i
  SIGNAL serial_line_s : std_logic;
  SIGNAL received_byte_s : uart_byte_t; --! wire for rx_data_o
  SIGNAL valid_pulse_s : std_logic; --! wire for rx_valid_o
  SIGNAL done_pulse_s : std_logic; --! wire for tx_done_o
  SIGNAL baud_pulse_s : std_logic; --! wire for baud_tick_o
  SIGNAL valid_count_s : natural := 0; --! valid pulses since 0 ns
  SIGNAL done_count_s : natural := 0; --! done pulses since 0 ns
  SIGNAL baud_pulse_count_s : natural := 0; --! baud ticks since 0 ns
  SIGNAL sim_end_s : std_logic := '0'; --! stops the clock

BEGIN

  -- The wires are not named like signals inside the dut: baud_tick_s is
  -- a name in uart_top, rx_valid_s, tx_line_s and tx_done_s are names in
  -- its blocks.

  --! @brief Puts the DUT into the tb, it has no generics. The line of the
  --! transmitter is joined to the line of the receiver (loopback).
  dut : uart_top_e
    PORT MAP(
      clk_i => clk_s,
      rst_i => rst_s,
      baud_select_i => rate_select_s,
      rx_line_i => serial_line_s,
      tx_data_i => data_byte_s,
      tx_start_i => start_pulse_s,
      rx_data_o => received_byte_s,
      rx_valid_o => valid_pulse_s,
      tx_line_o => serial_line_s,
      tx_done_o => done_pulse_s,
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

  --! @brief Counts the rising edges at which rx_valid_o, tx_done_o and
  --! baud_tick_o are read as '1', one counter for each
  count_p : PROCESS(clk_s)
  BEGIN
    IF (clk_s'event AND clk_s = '1') THEN
      IF (valid_pulse_s = '1') THEN
        valid_count_s <= valid_count_s + 1;
      END IF;
      IF (done_pulse_s = '1') THEN
        done_count_s <= done_count_s + 1;
      END IF;
      IF (baud_pulse_s = '1') THEN
        baud_pulse_count_s <= baud_pulse_count_s + 1;
      END IF;
    END IF;
  END PROCESS count_p;

  --! @brief Sends the bytes and checks the five outputs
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

    --! @brief Checks the five outputs, one check per output
    PROCEDURE check_outputs (byte_i : IN uart_byte_t;
      valid_i : IN std_logic; line_i : IN std_logic;
      done_i : IN std_logic; baud_i : IN std_logic; msg_i : IN string) IS
    BEGIN
      check(received_byte_s = byte_i, msg_i & ": rx_data_o");
      check(valid_pulse_s = valid_i, msg_i & ": rx_valid_o");
      check(serial_line_s = line_i, msg_i & ": tx_line_o");
      check(done_pulse_s = done_i, msg_i & ": tx_done_o");
      check(baud_pulse_s = baud_i, msg_i & ": baud_tick_o");
    END PROCEDURE check_outputs;

    --! @brief Checks the five outputs after each of n_i rising edges
    PROCEDURE check_edges (n_i : IN positive; byte_i : IN uart_byte_t;
      valid_i : IN std_logic; line_i : IN std_logic;
      done_i : IN std_logic; baud_i : IN std_logic; msg_i : IN string) IS
    BEGIN
      FOR i IN 1 TO n_i LOOP
        WAIT UNTIL clk_s = '1';
        WAIT FOR settle_c;
        check_outputs(byte_i, valid_i, line_i, done_i, baud_i, msg_i);
      END LOOP;
    END PROCEDURE check_edges;

    --! @brief Checks the three counts since 0 ns, one check per count
    PROCEDURE check_count (valid_count_i : IN natural;
      done_count_i : IN natural; baud_count_i : IN natural;
      msg_i : IN string) IS
    BEGIN
      check(valid_count_s = valid_count_i, msg_i & ": valid pulses");
      check(done_count_s = done_count_i, msg_i & ": done pulses");
      check(baud_pulse_count_s = baud_count_i, msg_i & ": baud ticks");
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
    -- uart_top has no logic of its own, and its three blocks have their
    -- own testbenches. This testbench looks for wiring faults: a port on
    -- the wrong pin, an output left open, the selection not passed on.
    -- Loopback: the testbench joins tx_line_o to rx_line_i. A byte that
    -- is sent comes back on rx_data_o. So the receiver checks the line of
    -- the transmitter, and one byte goes through every port of the block.
    -- The baud tick is made inside the dut and is seen on baud_tick_o:
    -- every 814 clock periods at 9600 baud, every 407 at 19200 baud. One
    -- bit is 16 baud ticks.
    -- "After the rising edge at x": the output has the new value from
    -- this edge on.
    -- S = the rising edge that reads tx_start_i. In T2 and T4 a baud tick
    -- is read at S too. Then the line goes to '0' after S + 1, the valid
    -- pulse comes 9.5 bit times later and the done pulse comes after
    -- S + 10 bit times.
    -- A pulse is checked at the rising edge before it, at the pulse and
    -- at 1 + margin_c rising edges after it. Each of these rising edges
    -- checks all five outputs.
    -- The stretches between two events are not checked edge by edge. A
    -- pulse at a wrong place is found by the counts.
    -- The counts run from 0 ns. A reset does not clear them.
    -- Time comments: first the rising edge, then the action.

    -- T1: reset
    -- Does: reset is on from 0 ns to 23 ns. Nothing is sent.
    -- Expects: rx_data_o is x"00", the line is '1', and there is no valid
    -- pulse, no done pulse and no baud tick at the rising edges 4, 12 and
    -- 20 ns.
    -- Why: every later test starts from this known state. An output that
    -- is not joined to its block is 'U' here.
    -- Finds: an output OPEN; tx_line_o swapped with another output;
    -- baud_tick_o tied to '1', inverted or not driven; reset of baud_gen
    -- or of uart_rx tied to '0'.
    -- rising edges 4 to 20 ns, checks 5 to 21 ns
    check_edges(3, x"00", '0', '1', '0', '0', "T1: during the reset");
    WAIT FOR clk_period_c / 4; -- rising edge at 20 ns, now 23 ns
    rst_s <= '0';

    -- T2: one byte at 9600 baud
    -- Does: x"57" is sent. The start is read at S = 13060 ns, at the same
    -- rising edge as a baud tick. This is the frame of tb_uart_tx T2 and
    -- of tb_uart_rx T2.
    -- Expects: valid pulse after 1002892 ns (S + 123729 clock periods)
    -- with x"57" on rx_data_o. Done pulse after 1054980 ns (S + 130240).
    -- baud_tick_o is '1' at the check before the done pulse: this baud
    -- tick ends the stop bit. Counts: 1 valid pulse, 1 done pulse, 163
    -- baud ticks.
    -- Why: one byte goes through the whole block: tx_data_i, tx_start_i,
    -- the transmitter, the line, the receiver, rx_data_o. Both pulses
    -- come at the rising edges of tb_uart_rx and tb_uart_tx, so both
    -- directions count the baud tick of 9600 baud. 163 baud ticks until
    -- 1055013 ns are one every 814 clock periods.
    -- Finds: baud_tick_i of the receiver or of the transmitter tied to a
    -- constant; rx_line_i and tx_start_i swapped; tx_data_i not joined;
    -- rx_valid_o and tx_done_o swapped; baud_select_i tied to '1';
    -- baud_tick_o tied to '0'.
    wait_edges(1629); -- rising edge at 13052 ns, now 13053 ns
    send_byte(x"57"); -- rising edge at 13052 ns, '1' at 13055 ns
    -- 9.5 bit times
    -- rising edge at 1002876 ns, now 1002877 ns
    wait_edges(19 * bit_time_9600_tb_c / 2);
    -- rising edge at 1002884 ns, check at 1002885 ns
    check_edges(1, x"57", '0', '1', '0', '0', "T2: before the valid pulse");
    -- rising edge at 1002892 ns, check at 1002893 ns
    check_edges(1, x"57", '1', '1', '0', '0', "T2: valid pulse");
    -- rising edges 1002900 to 1002924 ns, checks 1002901 to 1002925 ns
    check_edges(1 + margin_c, x"57", '0', '1', '0', '0',
                "T2: after the valid pulse");
    -- the done pulse comes half a bit time - 1 after the valid pulse
    -- rising edge at 1054964 ns, now 1054965 ns
    wait_edges(bit_time_9600_tb_c / 2 - 4 - margin_c);
    -- rising edge at 1054972 ns, check at 1054973 ns
    check_edges(1, x"57", '0', '1', '0', '1', "T2: before the done pulse");
    -- rising edge at 1054980 ns, check at 1054981 ns
    check_edges(1, x"57", '0', '1', '1', '0', "T2: done pulse");
    -- rising edges 1054988 to 1055012 ns, checks 1054989 to 1055013 ns
    check_edges(1 + margin_c, x"57", '0', '1', '0', '0',
                "T2: after the done pulse");
    check_count(1, 1, 163, "T2");

    -- T3: reset in a frame
    -- Does: x"A8" is sent, its start is read at 1061492 ns together with
    -- a baud tick. Reset on at 1067999 ns, in the start bit: the line is
    -- '0' and the next baud tick is on baud_tick_o. Reset off at
    -- 1068015 ns.
    -- Expects: before the reset rx_data_o is still x"57", the line is '0'
    -- and baud_tick_o is '1'. At 1068000 ns, before the next rising edge
    -- at 1068004 ns: rx_data_o is x"00", the line is '1', baud_tick_o is
    -- '0', no pulse.
    -- Why: the reset must reach all three blocks, and it is an
    -- asynchronous reset (it works without a rising edge). T1 cannot show
    -- this for the transmitter: in the simulation its line is '1' from
    -- the first rising edge on, also without a reset. Here three outputs
    -- differ from their reset value when the reset comes.
    -- Finds: reset of uart_tx tied to '0' or joined to baud_select_i;
    -- rx_data_o joined to tx_data_i (it would be x"A8" before the reset).
    -- the next baud tick is read 814 clock periods after the one of the
    -- done pulse
    -- rising edge at 1061484 ns, now 1061485 ns
    wait_edges(baud_div_9600_tb_c - 2 - margin_c);
    send_byte(x"A8"); -- rising edge at 1061484 ns, '1' at 1061487 ns
    -- rising edge at 1067988 ns, now 1067989 ns
    wait_edges(baud_div_9600_tb_c - 1);
    -- rising edge at 1067996 ns, check at 1067997 ns
    check_edges(1, x"57", '0', '0', '0', '1', "T3: before the reset");
    WAIT FOR clk_period_c / 4; -- rising edge at 1067996 ns, now 1067999 ns
    rst_s <= '1';
    WAIT FOR settle_c; -- 1068000 ns, no rising edge since the reset
    check_outputs(x"00", '0', '1', '0', '0', "T3: reset not at once");
    wait_edges(2); -- rising edge at 1068012 ns, now 1068013 ns
    WAIT FOR clk_period_c / 4; -- rising edge at 1068012 ns, now 1068015 ns
    rst_s <= '0';

    -- T4: one byte at 19200 baud
    -- Does: selection '1' at 1068015 ns, together with the end of the
    -- reset. baud_gen reads it at the next rising edge. x"A8" is sent,
    -- its start is read at S = 1071284 ns, at the same rising edge as a
    -- baud tick.
    -- Expects: the valid pulse of T2 with half the bit time: after
    -- 1566204 ns (S + 61865 clock periods) with x"A8" on rx_data_o.
    -- Counts: 2 valid pulses, 1 done pulse, 318 baud ticks (164 before the
    -- reset, 154 after it). The broken frame of T3 gives no pulse.
    -- Why: baud_select_i must reach baud_gen, and both directions must
    -- follow it. x"A8" is x"57" with every bit inverted, so each data
    -- wire has carried a '0' and a '1'. The done pulse of this frame is
    -- not waited for: its wire is checked in T2.
    -- Finds: baud_select_i tied to '0', joined to tx_start_i or to rst_i;
    -- the receiver or the transmitter on an own baud generator that stays
    -- at 9600 baud.
    rate_select_s <= '1'; -- rising edge at 1068012 ns, still 1068015 ns
    -- the first baud tick after the reset is read at 1068028 ns, the next
    -- one 407 clock periods later
    -- rising edge at 1071276 ns, now 1071277 ns
    wait_edges(baud_div_19200_tb_c + 1);
    send_byte(x"A8"); -- rising edge at 1071276 ns, '1' at 1071279 ns
    -- 9.5 bit times
    -- rising edge at 1566188 ns, now 1566189 ns
    wait_edges(19 * bit_time_19200_tb_c / 2);
    -- rising edge at 1566196 ns, check at 1566197 ns
    check_edges(1, x"A8", '0', '1', '0', '0', "T4: before the valid pulse");
    -- rising edge at 1566204 ns, check at 1566205 ns
    check_edges(1, x"A8", '1', '1', '0', '0', "T4: valid pulse");
    -- rising edges 1566212 to 1566236 ns, checks 1566213 to 1566237 ns
    check_edges(1 + margin_c, x"A8", '0', '1', '0', '0',
                "T4: after the valid pulse");
    check_count(2, 1, 318, "T4");

    -- Result, still at 1566237 ns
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

END tb_uart_top_a;