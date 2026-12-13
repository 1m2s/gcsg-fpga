--! @file  tb_gcsg_top.vhd
--! @brief  Self-checking testbench of the group top level
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;
  USE ieee.numeric_std.ALL;
LIBRARY work;
  USE work.uart_p.ALL;
  USE work.gcsg_pkg.ALL;

--! @brief Testbench has no ports
ENTITY tb_gcsg_top_e IS
END tb_gcsg_top_e;

--! @brief Clock, pendulum, PC, pin counters and checks for gcsg_top_e
ARCHITECTURE tb_gcsg_top_a OF tb_gcsg_top_e IS

  CONSTANT clk_period_c : time := 8 ns; --! 125 MHz
  CONSTANT settle_c : time := 1 ns; --! wait before a check
  --
  --! expected clock periods of one bit at 9600 baud
  CONSTANT bit_time_9600_tb_c : positive := 13021;
  --! bit times from one start bit of a reply to the next start bit
  CONSTANT frame_bits_tb_c : positive := 11;
  --! clock periods for which one passage blocks the beam: 1.2 ms
  CONSTANT blocked_time_tb_c : positive := 150000;
  --! clock periods from the start of the passage to the first command
  CONSTANT count_start_tb_c : positive := 300000;
  CONSTANT margin_c : positive := 3; --! extra rising edges after an event

  SIGNAL clk_s : std_logic := '0'; --! clock
  SIGNAL rst_s : std_logic := '1'; --! reset button, wire for rst_i
  SIGNAL sensor_s : std_logic := '0'; --! light gate, wire for sensor_i
  SIGNAL pc_line_s : std_logic := '1'; --! line from the PC, wire for rx_i
  SIGNAL fpga_line_s : std_logic; --! line to the PC, wire for tx_o
  SIGNAL test_pulse_s : std_logic; --! wire for test_o
  SIGNAL error_pulse_s : std_logic; --! wire for err_o
  --
  --! clock periods with the line to the PC at '0' since 0 ns
  SIGNAL line_low_count_s : natural := 0;
  --! clock periods with err_o at '1' since 0 ns
  SIGNAL error_count_s : natural := 0;
  SIGNAL sim_end_s : std_logic := '0'; --! stops the clock

BEGIN

  -- The wires are not named like signals inside the dut: rst_sync_s,
  -- period_s and the uart_..._s signals are names in gcsg_top.

  --! @brief Puts the DUT into the tb, the group top level has no generics
  dut : gcsg_top_e
    PORT MAP(
      clk_i => clk_s,
      rst_i => rst_s,
      sensor_i => sensor_s,
      rx_i => pc_line_s,
      tx_o => fpga_line_s,
      test_o => test_pulse_s,
      err_o => error_pulse_s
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

  --! @brief Counts the rising edges at which tx_o is read as '0' and the
  --! rising edges at which err_o is read as '1'. One counter for each.
  count_p : PROCESS(clk_s)
  BEGIN
    IF (clk_s'event AND clk_s = '1') THEN
      IF (fpga_line_s = '0') THEN
        line_low_count_s <= line_low_count_s + 1;
      END IF;
      IF (error_pulse_s = '1') THEN
        error_count_s <= error_count_s + 1;
      END IF;
    END IF;
  END PROCESS count_p;

  --! @brief Plays the pendulum and the PC and checks the pins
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

    --! @brief Checks the line, the test pulse and the error pulse now,
    --! one check per output
    PROCEDURE check_outputs (line_i : IN std_logic; test_i : IN std_logic;
      err_i : IN std_logic; msg_i : IN string) IS
    BEGIN
      check(fpga_line_s = line_i, msg_i & ": tx_o");
      check(test_pulse_s = test_i, msg_i & ": test_o");
      check(error_pulse_s = err_i, msg_i & ": err_o");
    END PROCEDURE check_outputs;

    --! @brief Does these three checks after each of n_i rising edges
    PROCEDURE check_edges (n_i : IN positive; line_i : IN std_logic;
      test_i : IN std_logic; err_i : IN std_logic; msg_i : IN string) IS
    BEGIN
      FOR i IN 1 TO n_i LOOP
        WAIT UNTIL clk_s = '1';
        WAIT FOR settle_c;
        check_outputs(line_i, test_i, err_i, msg_i);
      END LOOP;
    END PROCEDURE check_edges;

    --! @brief Checks the counts of the line and of err_o since 0 ns, one
    --! check per count
    PROCEDURE check_count (line_count_i : IN natural;
      error_count_i : IN natural; msg_i : IN string) IS
    BEGIN
      check(line_low_count_s = line_count_i, msg_i & ": line low");
      check(error_count_s = error_count_i, msg_i & ": err_o high");
    END PROCEDURE check_count;

    --! @brief Waits for n_i rising edges and settle_c, without a check
    PROCEDURE wait_edges (n_i : IN positive) IS
    BEGIN
      FOR i IN 1 TO n_i LOOP
        WAIT UNTIL clk_s = '1';
      END LOOP;
      WAIT FOR settle_c;
    END PROCEDURE wait_edges;

    --! @brief Plays the pendulum: sets sensor_i to '1' 2 ns after the
    --! call, for blocked_time_tb_c clock periods. The procedure returns
    --! at once, sensor_i goes back to '0' later by itself.
    PROCEDURE send_passage IS
    BEGIN
      WAIT FOR clk_period_c / 4;
      sensor_s <= '1', '0' AFTER blocked_time_tb_c * clk_period_c;
    END PROCEDURE send_passage;

    --! @brief Plays the PC: puts the characters of text_i on rx_i, one
    --! frame after the other without a gap. A frame is the start bit,
    --! the 8 data bits with bit 0 first and the stop bit. One bit is
    --! bit_time_i clock periods long. The first start bit begins 2 ns
    --! after the call. The procedure returns when the start bit of the
    --! last character begins, the line sends that frame by itself.
    PROCEDURE send_text (text_i : IN string; bit_time_i : IN positive) IS
      VARIABLE byte_v : uart_byte_t; --! one character as 8 bits
    BEGIN
      WAIT FOR clk_period_c / 4;
      FOR i IN text_i'range LOOP
        -- the number of the character in the ASCII table, as 8 bits
        byte_v := std_logic_vector(
          to_unsigned(character'pos(text_i(i)), uart_width_c));
        pc_line_s <= '0',
          byte_v(0) AFTER 1 * bit_time_i * clk_period_c,
          byte_v(1) AFTER 2 * bit_time_i * clk_period_c,
          byte_v(2) AFTER 3 * bit_time_i * clk_period_c,
          byte_v(3) AFTER 4 * bit_time_i * clk_period_c,
          byte_v(4) AFTER 5 * bit_time_i * clk_period_c,
          byte_v(5) AFTER 6 * bit_time_i * clk_period_c,
          byte_v(6) AFTER 7 * bit_time_i * clk_period_c,
          byte_v(7) AFTER 8 * bit_time_i * clk_period_c,
          '1' AFTER 9 * bit_time_i * clk_period_c;
        IF (i /= text_i'high) THEN
          WAIT FOR 10 * bit_time_i * clk_period_c;
        END IF;
      END LOOP;
    END PROCEDURE send_text;

    --! @brief Plays the PC: reads the characters of text_i from tx_o and
    --! checks them, one check per character: start bit '0', the 8 data
    --! bits, stop bit '1'. It is called 1 ns after the rising edge at
    --! which the first start bit begins. The first bit is read half a
    --! bit later, each other bit bit_time_i clock periods after the bit
    --! before. The next start bit is frame_bits_tb_c bit times after the
    --! one before. The procedure ends in the middle of the last stop bit.
    PROCEDURE take_text (text_i : IN string; bit_time_i : IN positive;
      msg_i : IN string) IS
      --! the frame as it is read: bit 0 is the start bit, the highest
      --! bit is the stop bit
      VARIABLE frame_v : std_logic_vector(uart_width_c + 1 DOWNTO 0);
      VARIABLE byte_v : uart_byte_t; --! one expected character as 8 bits
    BEGIN
      FOR i IN text_i'range LOOP
        -- to the middle of the start bit
        wait_edges(bit_time_i / 2);
        frame_v(0) := fpga_line_s;
        FOR bit_nr IN 1 TO uart_width_c + 1 LOOP
          wait_edges(bit_time_i);
          frame_v(bit_nr) := fpga_line_s;
        END LOOP;
        -- the number of the character in the ASCII table, as 8 bits
        byte_v := std_logic_vector(
          to_unsigned(character'pos(text_i(i)), uart_width_c));
        check(frame_v = '1' & byte_v & '0',
              msg_i & ": character " & integer'image(i) & ": tx_o");
        IF (i /= text_i'high) THEN
          -- to the end of the stop bit and over the idle bit times
          -- behind it, the next start bit begins there
          wait_edges((frame_bits_tb_c - uart_width_c - 1) * bit_time_i
                     - bit_time_i / 2);
        END IF;
      END LOOP;
    END PROCEDURE take_text;

  BEGIN

    -- Times are for clk_period_c = 8 ns and margin_c = 3.
    -- Rising edges: 4, 12, 20, ... ns. A check is 1 ns after its edge.
    -- sensor_i and rx_i change 3 ns after a rising edge.
    -- The blocks of the group have their own testbenches. This testbench
    -- looks for wiring faults in gcsg_top: a port on the wrong signal, an
    -- output left open, a reset that is not passed on. It sees only the
    -- pins. send_passage plays the pendulum, send_text and take_text
    -- play the PC.
    -- The loop: a command of the PC goes in at rx_i and through the UART
    -- to the Registers, the reply comes back through the UART at tx_o.
    -- "W" address value writes a register, "R" address reads one, the
    -- reply to a read is the value as two characters, CR, LF. The period
    -- of the DataPath is read through the same loop.
    -- "After the rising edge at x": the pin has the new value from this
    -- edge on.
    -- The group top level has no generics, so all times are real: one
    -- bit is 13021 clock periods at 9600 baud, the debounce time of the
    -- DataPath is 1 ms, one microsecond is 125 clock periods.
    -- E = the rising edge that reads the valid pulse of the last
    -- character of a command. The start bit of a reply does not begin a
    -- fixed time after E: the transmitter starts every character at its
    -- next baud pulse, and its baud rate counter runs since the reset.
    -- So the characters of a reply are 11 bit times apart, the stop bit
    -- and one idle bit time (frame_bits_tb_c). The next command is sent
    -- only after the reply has ended.
    -- A start bit is checked at two rising edges: the last one before it
    -- and the first one of it. take_text follows at once.
    -- count_p counts from 0 ns, a reset does not clear the counts: the
    -- clock periods with the line to the PC at '0' and with err_o at
    -- '1'. The line count guards the stretches without a check: no bit
    -- that was not expected.
    -- The times, the counts and the values of the period are from a run
    -- of the blocks as they were delivered (GHDL 4.1.0).
    -- Not in the top level today, so not tested: STATUS and SINE_SAMPLE
    -- (constant 0), the baud rate bit (9600 baud only), latch_o and
    -- rw_regs_o (open).
    -- Time comments: first the rising edge, then the action.

    -- T1: reset
    -- Does: the button is pressed from 0 ns to 23 ns. Nothing is sent.
    -- Expects: the line to the PC '1', no test pulse, no error pulse at
    -- the rising edges 4, 12 and 20 ns.
    -- Why: every later test starts from this known state. A pin that is
    -- not joined to its block is 'U' here.
    -- Finds: an output OPEN; the button or rst_sync_s not joined to
    -- rst_sync; the UART never reset.
    -- rising edges 4 to 20 ns, checks 5 to 21 ns
    check_edges(3, '1', '0', '0', "T1: during the reset");
    WAIT FOR clk_period_c / 4; -- rising edge at 20 ns, now 23 ns
    rst_s <= '0';

    -- T2: start after the reset
    -- Does: nothing. The button was released at 23 ns.
    -- Expects: the reset values at the rising edges 28 and 36 ns too.
    -- The first test pulse after 44 ns, for one clock period.
    -- Why: rst_sync holds the reset for two more rising edges, then all
    -- blocks start together. The baud rate counter of the receiver runs
    -- by itself and test_o shows its count 1: the pulse shows the rising
    -- edge at which the reset of the UART ended.
    -- Finds: the UART reset by the button and not by rst_sync_s; test_o
    -- not joined to the UART.
    -- rising edges 28 and 36 ns, checks 29 and 37 ns
    check_edges(2, '1', '0', '0', "T2: before the test pulse");
    -- rising edge at 44 ns, check at 45 ns
    check_edges(1, '1', '1', '0', "T2: first test pulse");
    -- rising edges 52 to 76 ns, checks 53 to 77 ns
    check_edges(1 + margin_c, '1', '0', '0', "T2: after the test pulse");

    -- T3: write and read back
    -- Does: the PC sends "W3A5" and "R3" at 9600 baud, from 104247 ns
    -- on: register 3 gets x"A5" and is read. E = 6302292 ns.
    -- Expects: no reply to the write. The reply "A5" CR LF to the read,
    -- its start bit begins after 6354292 ns, E + 6500: at the next
    -- baud pulse of the transmitter. Line low for 325525 clock
    -- periods: the 25 '0' bits of the reply, 13021 each. No error pulse.
    -- Why: this is the loop. A command goes through the UART to the
    -- Registers, the reply through the Registers and the UART back to
    -- the PC. x"A5" is not the reset value of register 3 (x"7F"), so the
    -- write has reached the register. The reply has four characters: the
    -- Registers start each one after the pulse of the UART at the end of
    -- the character before.
    -- Finds: rx_i, ascii_o or rx_ready_o not joined to its block;
    -- tx_data_o or tx_start_o not joined to the UART; the received byte
    -- joined back to the transmitter; tx_busy_i tied to '0' or to '1':
    -- then the reply stops after its first character or never starts.
    -- rising edge at 104244 ns, now 104245 ns
    wait_edges(bit_time_9600_tb_c);
    -- first start bit at 104247 ns, start bit of the last "3" at
    -- 5312647 ns
    send_text("W3A5" & "R3", bit_time_9600_tb_c);
    -- rising edge at 6354276 ns, now 6354277 ns
    wait_edges(130204);
    -- rising edge at 6354284 ns, check at 6354285 ns
    check_edges(1, '1', '0', '0', "T3: before the reply");
    -- rising edge at 6354292 ns, check at 6354293 ns
    check_edges(1, '0', '0', '0', "T3: start bit");
    -- first bit read at 6406373 ns, last bit at 10781429 ns
    take_text("A5" & CR & LF, bit_time_9600_tb_c, "T3: reply");
    check_count(325525, 0, "T3"); -- still 10781429 ns

    -- T4: period of the DataPath
    -- Does: one passage blocks the beam for 1.2 ms: sensor_i '1' at
    -- 10885599 ns, '0' at 12085599 ns. Then the PC reads the four
    -- period registers, one after the other: "R9", "RA", "RB", "RC".
    -- Expects: the DataPath sees the end of the passage 1 ms later and
    -- counts the microseconds from the rising edge at 13085628 ns on.
    -- It counts on, no second passage comes. Each register is read one
    -- rising edge after its E, at another count:
    --   "R9": E = 15316924 ns, count 00002231, reply "31" CR LF
    --   "RA": E = 21979540 ns, count 00008893, reply "88" CR LF
    --   "RB": E = 28646292 ns, count 00015560, reply "01" CR LF
    --   "RC": E = 35313044 ns, count 00022227, reply "00" CR LF
    -- Line low for 1328142 clock periods more: 102 '0' bits. The start
    -- bit of each reply begins at a baud pulse of the transmitter.
    -- Why: the period of the DataPath reaches the PC through the
    -- Registers and the UART. Each byte of period_o is on its own
    -- register, byte 0 on address 9. The counts are from a run of the
    -- delivered blocks: the count is not stored, so the four bytes do
    -- not belong to one count.
    -- Finds: sensor_i not joined to the DataPath; period_o OPEN; two
    -- bytes of the period swapped at ro_regs_i; a period register tied
    -- to the constant. Not found: byte 3 tied to the constant, it is 00
    -- before one second.
    -- rising edge at 10885596 ns, now 10885597 ns
    wait_edges(bit_time_9600_tb_c);
    send_passage; -- '1' at 10885599 ns
    -- rising edge at 13285596 ns, now 13285597 ns
    wait_edges(count_start_tb_c);
    -- first start bit at 13285599 ns, start bit of the "9" at 14327279 ns
    send_text("R9", bit_time_9600_tb_c);
    -- rising edge at 15416892 ns, now 15416893 ns
    wait_edges(136202);
    -- rising edge at 15416900 ns, check at 15416901 ns
    check_edges(1, '1', '0', '0', "T4: before byte 0");
    -- rising edge at 15416908 ns, check at 15416909 ns
    check_edges(1, '0', '0', '0', "T4: start bit of byte 0");
    -- first bit read at 15468989 ns, last bit at 19844045 ns
    take_text("31" & CR & LF, bit_time_9600_tb_c, "T4: byte 0");
    -- rising edge at 19948212 ns, now 19948213 ns
    wait_edges(bit_time_9600_tb_c);
    -- first start bit at 19948215 ns, start bit of the "A" at 20989895 ns
    send_text("RA", bit_time_9600_tb_c);
    -- rising edge at 22083644 ns, now 22083645 ns
    wait_edges(136719);
    -- rising edge at 22083652 ns, check at 22083653 ns
    check_edges(1, '1', '0', '0', "T4: before byte 1");
    -- rising edge at 22083660 ns, check at 22083661 ns
    check_edges(1, '0', '0', '0', "T4: start bit of byte 1");
    -- first bit read at 22135741 ns, last bit at 26510797 ns
    take_text("88" & CR & LF, bit_time_9600_tb_c, "T4: byte 1");
    -- rising edge at 26614964 ns, now 26614965 ns
    wait_edges(bit_time_9600_tb_c);
    -- first start bit at 26614967 ns, start bit of the "B" at 27656647 ns
    send_text("RB", bit_time_9600_tb_c);
    -- rising edge at 28750396 ns, now 28750397 ns
    wait_edges(136719);
    -- rising edge at 28750404 ns, check at 28750405 ns
    check_edges(1, '1', '0', '0', "T4: before byte 2");
    -- rising edge at 28750412 ns, check at 28750413 ns
    check_edges(1, '0', '0', '0', "T4: start bit of byte 2");
    -- first bit read at 28802493 ns, last bit at 33177549 ns
    take_text("01" & CR & LF, bit_time_9600_tb_c, "T4: byte 2");
    -- rising edge at 33281716 ns, now 33281717 ns
    wait_edges(bit_time_9600_tb_c);
    -- first start bit at 33281719 ns, start bit of the "C" at 34323399 ns
    send_text("RC", bit_time_9600_tb_c);
    -- rising edge at 35417148 ns, now 35417149 ns
    wait_edges(136719);
    -- rising edge at 35417156 ns, check at 35417157 ns
    check_edges(1, '1', '0', '0', "T4: before byte 3");
    -- rising edge at 35417164 ns, check at 35417165 ns
    check_edges(1, '0', '0', '0', "T4: start bit of byte 3");
    -- first bit read at 35469245 ns, last bit at 39844301 ns
    take_text("00" & CR & LF, bit_time_9600_tb_c, "T4: byte 3");
    check_count(1653667, 0, "T4"); -- still 39844301 ns

    -- T5: rejected write
    -- Does: "W9" at 9600 baud, from 39948471 ns on: a write to address
    -- 9, which is read only. E = 41979796 ns.
    -- Expects: one error pulse after E, for one clock period. One
    -- rising edge before it test_o is '1': it shows the valid pulse of
    -- the receiver. No reply: nothing on the line since T4.
    -- Why: err_o of the Registers reaches its pin. A rejected command
    -- gets no reply from this block.
    -- Finds: err_o OPEN or joined to another output.
    -- rising edge at 39948468 ns, now 39948469 ns
    wait_edges(bit_time_9600_tb_c);
    -- first start bit at 39948471 ns, start bit of the "9" at 40990151 ns
    send_text("W9", bit_time_9600_tb_c);
    -- rising edge at 41979780 ns, now 41979781 ns
    wait_edges(123704);
    -- rising edge at 41979788 ns, check at 41979789 ns
    check_edges(1, '1', '1', '0', "T5: before the error pulse");
    -- rising edge at 41979796 ns, check at 41979797 ns
    check_edges(1, '1', '0', '1', "T5: error pulse");
    -- rising edges 41979804 to 41979828 ns, checks
    -- 41979805 to 41979829 ns
    check_edges(1 + margin_c, '1', '0', '0', "T5: after the error pulse");
    -- rising edge at 42188164 ns, now 42188165 ns
    wait_edges(2 * bit_time_9600_tb_c);
    check_count(1653667, 1, "T5"); -- still 42188165 ns

    -- T6: reset in a run
    -- Does: "R3" from 42188167 ns on. The start bit of the reply begins
    -- after 44271444 ns. Button on at 44271445 ns, off at 44271447 ns:
    -- 2 ns, with no edge of the clock in between. Then "R3" and "RA"
    -- again.
    -- Expects: at 44271446 ns, at once: the line '1', no test pulse,
    -- no error pulse. The cut start bit is not counted, no rising edge
    -- reads it. After the reset "R3" gives "7F" CR LF, the reset value
    -- and no longer "A5", and "RA" gives "00" CR LF: the count is 0 and
    -- stays 0 without a passage. Line low for 651050 clock periods
    -- more: 23 and 27 '0' bits.
    -- Why: rst_sync sets the reset of all blocks without an edge of the
    -- clock, and every block gets it.
    -- Finds: the Registers or the DataPath never reset; rst_sync_s not
    -- joined to the UART.
    -- first start bit at 42188167 ns, start bit of the "3" at 43229847 ns
    send_text("R3", bit_time_9600_tb_c);
    -- rising edge at 44271428 ns, now 44271429 ns
    wait_edges(130198);
    -- rising edge at 44271436 ns, check at 44271437 ns
    check_edges(1, '1', '0', '0', "T6: before the reply");
    -- rising edge at 44271444 ns, check at 44271445 ns
    check_edges(1, '0', '0', '0', "T6: before the reset");
    rst_s <= '1';
    WAIT FOR settle_c; -- 44271446 ns, no rising edge since the reset
    check_outputs('1', '0', '0', "T6: reset at once");
    WAIT FOR settle_c; -- 44271447 ns, 1 ns before the falling edge
    rst_s <= '0';
    -- rising edge at 44375612 ns, now 44375613 ns
    wait_edges(bit_time_9600_tb_c);
    -- first start bit at 44375615 ns, start bit of the "3" at 45417295 ns
    send_text("R3", bit_time_9600_tb_c);
    -- rising edge at 46458980 ns, now 46458981 ns
    wait_edges(130211);
    -- rising edge at 46458988 ns, check at 46458989 ns
    check_edges(1, '1', '0', '0', "T6: before the reset value");
    -- rising edge at 46458996 ns, check at 46458997 ns
    check_edges(1, '0', '0', '0', "T6: start bit of the reset value");
    -- first bit read at 46511077 ns, last bit at 50886133 ns
    take_text("7F" & CR & LF, bit_time_9600_tb_c, "T6: reset value");
    -- rising edge at 50990300 ns, now 50990301 ns
    wait_edges(bit_time_9600_tb_c);
    -- first start bit at 50990303 ns, start bit of the "A" at 52031983 ns
    send_text("RA", bit_time_9600_tb_c);
    -- rising edge at 53125732 ns, now 53125733 ns
    wait_edges(136719);
    -- rising edge at 53125740 ns, check at 53125741 ns
    check_edges(1, '1', '0', '0', "T6: before byte 1");
    -- rising edge at 53125748 ns, check at 53125749 ns
    check_edges(1, '0', '0', '0', "T6: start bit of byte 1");
    -- first bit read at 53177829 ns, last bit at 57552885 ns
    take_text("00" & CR & LF, bit_time_9600_tb_c, "T6: byte 1");
    check_count(2304717, 1, "T6"); -- still 57552885 ns

    -- Result, still at 57552885 ns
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

END tb_gcsg_top_a;
