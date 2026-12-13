--! @file  tb_gcsg_top.vhd
--! @brief  Self-checking testbench of the integrated group design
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
  --! expected clock periods of one bit at 19200 baud
  CONSTANT bit_time_19200_tb_c : positive := 6510;
  --! bit times from one start bit of a reply to the next start bit
  CONSTANT frame_bits_tb_c : positive := 11;
  --! clock periods for which one passage blocks the beam: 1.2 ms
  CONSTANT blocked_time_tb_c : positive := 150000;
  --! clock periods from the start of one passage to the start of the
  --! next: 2.4 ms
  CONSTANT passage_time_tb_c : positive := 300000;
  CONSTANT margin_c : positive := 3; --! extra rising edges after an event

  SIGNAL clk_s : std_logic := '0'; --! clock
  SIGNAL rst_s : std_logic := '1'; --! reset button, wire for rst_i
  SIGNAL sensor_s : std_logic := '0'; --! light gate, wire for sensor_i
  SIGNAL pc_line_s : std_logic := '1'; --! line from the PC, wire for rx_i
  SIGNAL fpga_line_s : std_logic; --! line to the PC, wire for tx_o
  SIGNAL test_pulse_s : std_logic; --! wire for test_o
  SIGNAL error_pulse_s : std_logic; --! wire for err_o
  SIGNAL sample_value_s : sine_value_t; --! wire for sine_value_o
  SIGNAL hsync_pin_s : std_logic; --! wire for hsync_n_o
  SIGNAL vsync_pin_s : std_logic; --! wire for vsync_n_o
  SIGNAL red_value_s : vga_red_t; --! wire for red_o
  SIGNAL green_value_s : vga_green_t; --! wire for green_o
  SIGNAL blue_value_s : vga_blue_t; --! wire for blue_o
  --
  --! clock periods with the line to the PC at '0' since 0 ns
  SIGNAL line_low_count_s : natural := 0;
  --! clock periods with err_o at '1' since 0 ns
  SIGNAL error_count_s : natural := 0;
  --! sine_value_o as it was read at the rising edge before, it starts
  --! with the reset value
  SIGNAL value_prev_s : sine_value_t := x"80";
  SIGNAL change_count_s : natural := 0; --! changes of sine_value_o since 0 ns
  --
  --! clock periods with HSYNC low since 0 ns
  SIGNAL hsync_low_count_s : natural := 0;
  --! clock periods with VSYNC low since 0 ns
  SIGNAL vsync_low_count_s : natural := 0;
  --! clock periods with the green of the curve since 0 ns
  SIGNAL curve_count_s : natural := 0;
  SIGNAL sim_end_s : std_logic := '0'; --! stops the clock

BEGIN

  -- The wires are not named like signals inside the dut: rst_sync_s,
  -- period_s, status_s, black_s and the uart_..._s signals are names in
  -- gcsg_top, sine_value_s is a name in its blocks.

  --! @brief Puts the DUT into the tb, the group design has no generics
  dut : gcsg_top_e
    PORT MAP(
      clk_i => clk_s,
      rst_i => rst_s,
      sensor_i => sensor_s,
      rx_i => pc_line_s,
      tx_o => fpga_line_s,
      test_o => test_pulse_s,
      err_o => error_pulse_s,
      sine_value_o => sample_value_s,
      hsync_n_o => hsync_pin_s,
      vsync_n_o => vsync_pin_s,
      red_o => red_value_s,
      green_o => green_value_s,
      blue_o => blue_value_s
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

  --! @brief Counts the rising edges at which tx_o, hsync_n_o and
  --! vsync_n_o are read as '0', at which err_o is read as '1', at which
  --! green_o is read with the green of the curve, and at which
  --! sine_value_o is read with another value than at the rising edge
  --! before. One counter for each.
  count_p : PROCESS(clk_s)
  BEGIN
    IF (clk_s'event AND clk_s = '1') THEN
      IF (fpga_line_s = '0') THEN
        line_low_count_s <= line_low_count_s + 1;
      END IF;
      IF (error_pulse_s = '1') THEN
        error_count_s <= error_count_s + 1;
      END IF;
      IF (sample_value_s /= value_prev_s) THEN
        change_count_s <= change_count_s + 1;
      END IF;
      value_prev_s <= sample_value_s;
      IF (hsync_pin_s = '0') THEN
        hsync_low_count_s <= hsync_low_count_s + 1;
      END IF;
      IF (vsync_pin_s = '0') THEN
        vsync_low_count_s <= vsync_low_count_s + 1;
      END IF;
      IF (green_value_s = "111111") THEN
        curve_count_s <= curve_count_s + 1;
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

    --! @brief Checks the line, the test pulse, the error pulse, the sine
    --! value and the two syncs now, one check per output
    PROCEDURE check_outputs (line_i : IN std_logic; test_i : IN std_logic;
      err_i : IN std_logic; sine_i : IN sine_value_t;
      hsync_i : IN std_logic; vsync_i : IN std_logic; msg_i : IN string) IS
    BEGIN
      check(fpga_line_s = line_i, msg_i & ": tx_o");
      check(test_pulse_s = test_i, msg_i & ": test_o");
      check(error_pulse_s = err_i, msg_i & ": err_o");
      check(sample_value_s = sine_i, msg_i & ": sine_value_o");
      check(hsync_pin_s = hsync_i, msg_i & ": hsync_n_o");
      check(vsync_pin_s = vsync_i, msg_i & ": vsync_n_o");
    END PROCEDURE check_outputs;

    --! @brief Does these six checks after each of n_i rising edges
    PROCEDURE check_edges (n_i : IN positive; line_i : IN std_logic;
      test_i : IN std_logic; err_i : IN std_logic;
      sine_i : IN sine_value_t; hsync_i : IN std_logic;
      vsync_i : IN std_logic; msg_i : IN string) IS
    BEGIN
      FOR i IN 1 TO n_i LOOP
        WAIT UNTIL clk_s = '1';
        WAIT FOR settle_c;
        check_outputs(line_i, test_i, err_i, sine_i, hsync_i, vsync_i,
                      msg_i);
      END LOOP;
    END PROCEDURE check_edges;

    --! @brief Checks the three colours now, one check per output
    PROCEDURE check_colour (red_i : IN natural; green_i : IN natural;
      blue_i : IN natural; msg_i : IN string) IS
    BEGIN
      check(red_value_s = std_logic_vector(
              to_unsigned(red_i, vga_red_width_c)), msg_i & ": red_o");
      check(green_value_s = std_logic_vector(
              to_unsigned(green_i, vga_green_width_c)), msg_i & ": green_o");
      check(blue_value_s = std_logic_vector(
              to_unsigned(blue_i, vga_blue_width_c)), msg_i & ": blue_o");
    END PROCEDURE check_colour;

    --! @brief Checks the counts of the line, of err_o and of the sine
    --! since 0 ns, one check per count
    PROCEDURE check_count (line_count_i : IN natural;
      error_count_i : IN natural; change_count_i : IN natural;
      msg_i : IN string) IS
    BEGIN
      check(line_low_count_s = line_count_i, msg_i & ": line low");
      check(error_count_s = error_count_i, msg_i & ": err_o high");
      check(change_count_s = change_count_i, msg_i & ": sine changes");
    END PROCEDURE check_count;

    --! @brief Checks the three counts of the picture since 0 ns, one
    --! check per count
    PROCEDURE check_picture (hsync_count_i : IN natural;
      vsync_count_i : IN natural; curve_count_i : IN natural;
      msg_i : IN string) IS
    BEGIN
      check(hsync_low_count_s = hsync_count_i, msg_i & ": HSYNC low");
      check(vsync_low_count_s = vsync_count_i, msg_i & ": VSYNC low");
      check(curve_count_s = curve_count_i, msg_i & ": curve");
    END PROCEDURE check_picture;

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
    -- The blocks have their own testbenches. This testbench looks for
    -- wiring faults in gcsg_top: a port on the wrong signal, an output
    -- left open, a reset that is not passed on. It sees only the pins.
    -- send_passage plays the pendulum, send_text and take_text play the
    -- PC.
    -- A command of the PC goes in at rx_i and through the UART to the
    -- Registers, the reply comes back through the UART at tx_o. "W"
    -- address value writes a register, "R" address reads one. The reply
    -- to a read is the value as two characters, CR, LF. A write gets no
    -- reply.
    -- "After the rising edge at x": the pin has the new value from this
    -- edge on.
    -- The group design has no generics, so all times are real: one bit
    -- is 13021 clock periods at 9600 baud and 6510 at 19200 baud, the
    -- debounce time of the DataPath is 1 ms, one sample of the sine is
    -- 3906 clock periods at 1 kHz and 1953 at 2 kHz, one line 4000, one
    -- frame 2100000 (16.8 ms).
    -- E = the rising edge that reads the valid pulse of the last
    -- character of a command. A register is new after E + 1. The start
    -- bit of a reply does not begin a fixed time after E: the
    -- transmitter starts every character at its next baud pulse, and
    -- its baud rate counter runs since the reset. So the characters of
    -- a reply are 11 bit times apart, the stop bit and one idle bit time
    -- (frame_bits_tb_c). The next command is sent only after the reply
    -- has ended.
    -- A start bit is checked at two rising edges: the last one before it
    -- and the first one of it. take_text follows at once.
    -- CTRL is register 0: bit 1 is the baud rate, bit 2 the frequency,
    -- bit 3 the amplitude. Its three states in this run are x"00" after
    -- the reset, x"06" after T4 and x"0A" after T7: every two of the
    -- three bits differ in one of the states.
    -- count_p counts from 0 ns, a reset does not clear the counts: the
    -- clock periods with the line to the PC at '0' and with err_o at
    -- '1', the changes of sine_value_o, the clock periods with HSYNC
    -- low, with VSYNC low and with the green of the curve. The line
    -- count guards the stretches without a check: no bit that was not
    -- expected.
    -- The times of the replies, the sine values at them and the counts
    -- are from a run of the design (GHDL 4.1.0).
    -- Not tested: the register of the sine sample, it is the constant 0
    -- in the top level.
    -- Time comments: first the rising edge, then the action.

    -- T1: reset
    -- Does: the button is pressed from 0 ns to 23 ns. Nothing is sent.
    -- Expects: the line to the PC '1', no test pulse, no error pulse,
    -- sine_value_o x"80", both syncs '1' at the rising edges 4, 12 and
    -- 20 ns. All colours 0 at 21 ns.
    -- Why: every later test starts from this known state. A pin that is
    -- not joined to its block is 'U' here. The colours are checked only
    -- here: later only the green of the curve is counted.
    -- Finds: an output OPEN; the button or rst_sync_s not joined to
    -- rst_sync; the UART or sine_gen never reset.
    -- rising edges 4 to 20 ns, checks 5 to 21 ns
    check_edges(3, '1', '0', '0', x"80", '1', '1', "T1: during the reset");
    check_colour(0, 0, 0, "T1: during the reset"); -- still 21 ns
    WAIT FOR clk_period_c / 4; -- rising edge at 20 ns, now 23 ns
    rst_s <= '0';

    -- T2: start after the reset
    -- Does: nothing. The button was released at 23 ns.
    -- Expects: the reset values at the rising edges 28 and 36 ns too.
    -- The first test pulse after 44 ns, for one clock period. HSYNC low
    -- after 26292 ns. Sample 1, x"99", after 31292 ns.
    -- Why: rst_sync holds the reset for two more rising edges, then all
    -- blocks start together. The baud rate counter of the receiver, the
    -- VGA timing and the sine generator run by themselves: their first
    -- event shows the rising edge at which their reset ended. test_o
    -- shows the count 1 of the baud rate counter. HSYNC and sample 1
    -- come at the same times as in the top level of the own design.
    -- Finds: the UART, vga_sync or sine_gen reset by the button and not
    -- by rst_sync_s; vga_sync never reset; HSYNC and VSYNC swapped;
    -- test_o not joined to the UART.
    -- rising edges 28 and 36 ns, checks 29 and 37 ns
    check_edges(2, '1', '0', '0', x"80", '1', '1',
                "T2: before the test pulse");
    -- rising edge at 44 ns, check at 45 ns
    check_edges(1, '1', '1', '0', x"80", '1', '1', "T2: first test pulse");
    -- rising edges 52 to 76 ns, checks 53 to 77 ns
    check_edges(1 + margin_c, '1', '0', '0', x"80", '1', '1',
                "T2: after the test pulse");
    wait_edges(3278 - margin_c); -- rising edge at 26276 ns, now 26277 ns
    -- rising edge at 26284 ns, check at 26285 ns
    check_edges(1, '1', '0', '0', x"80", '1', '1', "T2: before HSYNC");
    -- rising edge at 26292 ns, check at 26293 ns
    check_edges(1, '1', '0', '0', x"80", '0', '1', "T2: HSYNC low");
    wait_edges(623); -- rising edge at 31276 ns, now 31277 ns
    -- rising edge at 31284 ns, check at 31285 ns
    check_edges(1, '1', '0', '0', x"80", '1', '1', "T2: sample 0");
    -- rising edge at 31292 ns, check at 31293 ns
    check_edges(1, '1', '0', '0', x"99", '1', '1', "T2: sample 1");

    -- T3: write and read back
    -- Does: the PC sends "W3A5" and "R3" at 9600 baud, from 135463 ns
    -- on: register 3 gets x"A5" and is read. E = 6333508 ns.
    -- Expects: no reply to the write. The reply "A5" CR LF to the read,
    -- its start bit begins after 6354292 ns, E + 2598: at the next
    -- baud pulse of the transmitter. Line low for 325525 clock
    -- periods: the 25 '0' bits of the reply, 13021 each. No error pulse.
    -- 345 samples of the sine, one every 3906 clock periods.
    -- Why: this is the loop. A command goes through the UART to the
    -- Registers, the reply through the Registers and the UART back to
    -- the PC. x"A5" is not the reset value of register 3 (x"7F"), so the
    -- write has reached the register. The reply has four characters: the
    -- Registers start each one after the pulse of the UART at the end of
    -- the character before. Register 3 is not CTRL: the baud rate and
    -- the sine stay as they are.
    -- Finds: rx_i, ascii_o or rx_ready_o not joined to its block;
    -- tx_data_o or tx_start_o not joined to the UART; the received byte
    -- joined back to the transmitter; tx_busy_i tied to '0': then the
    -- reply stops after its first character; the Registers never reset;
    -- the baud bit or the frequency bit of sine_gen taken from
    -- register 3.
    -- rising edge at 135460 ns, now 135461 ns
    wait_edges(bit_time_9600_tb_c);
    -- first start bit at 135463 ns, start bit of the last "3" at
    -- 5343863 ns
    send_text("W3A5" & "R3", bit_time_9600_tb_c);
    -- rising edge at 6354276 ns, now 6354277 ns
    wait_edges(126302);
    -- rising edge at 6354284 ns, check at 6354285 ns
    check_edges(1, '1', '0', '0', x"EA", '1', '1', "T3: before the reply");
    -- rising edge at 6354292 ns, check at 6354293 ns
    check_edges(1, '0', '0', '0', x"EA", '1', '1', "T3: start bit");
    -- first bit read at 6406373 ns, last bit at 10781429 ns
    take_text("A5" & CR & LF, bit_time_9600_tb_c, "T3: reply");
    check_count(325525, 0, 345, "T3"); -- still 10781429 ns

    -- T4: baud and frequency write
    -- Does: the PC sends "W006" at 9600 baud, from 10885599 ns on.
    -- CTRL, register 0, becomes x"06": 19200 baud, 2 kHz, full
    -- amplitude. E = 15000284 ns, CTRL is new after E + 1. Then "R0" at
    -- 19200 baud, from 15156487 ns on. E = 16172100 ns.
    -- Expects: the reply "06" CR LF at 19200 baud, its start bit begins
    -- after 16198076 ns. Line low for 162750 clock periods
    -- more: the 25 '0' bits of the reply, 6510 each. 697 changes of
    -- the sine: one sample every 3906 clock periods until the write,
    -- then one every 1953.
    -- Why: the baud bit of CTRL reaches the UART: the receiver takes
    -- "R0" at the new rate and the reply comes at the new rate. The
    -- frequency bit reaches sine_gen. In x"06" the baud bit and the
    -- frequency bit differ from the amplitude bit and from bit 0.
    -- Finds: rw_regs_o OPEN; the baud bit tied to '0' or taken from the
    -- amplitude bit or from bit 0; the two bits of sine_gen swapped; the
    -- frequency bit of sine_gen tied to '0' or taken from bit 0; the
    -- amplitude bit of sine_gen from the baud bit.
    -- rising edge at 10885596 ns, now 10885597 ns
    wait_edges(bit_time_9600_tb_c);
    -- first start bit at 10885599 ns, start bit of the "6" at 14010639 ns
    send_text("W006", bit_time_9600_tb_c);
    -- the "6" ends 10 bit times later, one more as margin
    -- rising edge at 15156484 ns, now 15156485 ns
    wait_edges(11 * bit_time_9600_tb_c);
    -- first start bit at 15156487 ns, start bit of the "0" at 15677287 ns
    send_text("R0", bit_time_19200_tb_c);
    -- rising edge at 16198060 ns, now 16198061 ns
    wait_edges(65097);
    -- rising edge at 16198068 ns, check at 16198069 ns
    check_edges(1, '1', '0', '0', x"EA", '1', '1', "T4: before the reply");
    -- rising edge at 16198076 ns, check at 16198077 ns
    check_edges(1, '0', '0', '0', x"EA", '1', '1', "T4: start bit");
    -- first bit read at 16224117 ns, last bit at 18411477 ns
    take_text("06" & CR & LF, bit_time_19200_tb_c, "T4: reply");
    check_count(488275, 0, 697, "T4"); -- still 18411477 ns

    -- T5: period of the pendulum
    -- Does: three passages, 2.4 ms apart. Each one blocks the beam for
    -- 1.2 ms: sensor_i '1' at 18463559, 20863559 and
    -- 23263559 ns. Then the PC reads STATUS and the four period
    -- registers at 19200 baud: "R8", "R9", "RA", "RB", "RC".
    -- Expects: the DataPath sees the end of each passage 1 ms later. It
    -- counts from the first end to the third: 4.8 ms. The replies are
    -- "02" for STATUS, a period is stored, and "99", "47", "00", "00"
    -- for the bytes 0 to 3: the period 00004799, in microseconds. Line
    -- low for 820260 clock periods more: 126 '0' bits.
    -- Why: the period of the pendulum reaches the PC through the
    -- DataPath, per_hold, the Registers and the UART. per_hold keeps the
    -- count of the latch pulse, so the four bytes belong to one period
    -- at any read time. The number is from a run of the delivered
    -- DataPath, it is one microsecond below 4800.
    -- Finds: sensor_i not joined to the DataPath; period_o or latch_o
    -- OPEN; the count of the DataPath joined to the Registers without
    -- per_hold; two bytes of the period swapped at ro_regs_i; a period
    -- register or STATUS tied to the constant. Not found: byte 2 or 3
    -- tied to the constant, they are 00 below 10 ms.
    -- rising edge at 18463556 ns, now 18463557 ns
    wait_edges(bit_time_19200_tb_c);
    send_passage; -- '1' at 18463559 ns
    -- rising edge at 20863556 ns, now 20863557 ns
    wait_edges(passage_time_tb_c);
    send_passage; -- '1' at 20863559 ns
    -- rising edge at 23263556 ns, now 23263557 ns
    wait_edges(passage_time_tb_c);
    send_passage; -- '1' at 23263559 ns
    -- rising edge at 25663556 ns, now 25663557 ns
    wait_edges(passage_time_tb_c);
    -- first start bit at 25663559 ns, start bit of the "8" at 26184359 ns
    send_text("R8", bit_time_19200_tb_c);
    -- rising edge at 26718220 ns, now 26718221 ns
    wait_edges(66733);
    -- rising edge at 26718228 ns, check at 26718229 ns
    check_edges(1, '1', '0', '0', x"C7", '1', '1', "T5: before STATUS");
    -- rising edge at 26718236 ns, check at 26718237 ns
    check_edges(1, '0', '0', '0', x"C7", '1', '1', "T5: start bit of STATUS");
    -- first bit read at 26744277 ns, last bit at 28931637 ns
    take_text("02" & CR & LF, bit_time_19200_tb_c, "T5: STATUS");
    -- rising edge at 28983716 ns, now 28983717 ns
    wait_edges(bit_time_19200_tb_c);
    -- first start bit at 28983719 ns, start bit of the "9" at 29504519 ns
    send_text("R9", bit_time_19200_tb_c);
    -- rising edge at 30051340 ns, now 30051341 ns
    wait_edges(68353);
    -- rising edge at 30051348 ns, check at 30051349 ns
    check_edges(1, '1', '0', '0', x"B1", '1', '1', "T5: before byte 0");
    -- rising edge at 30051356 ns, check at 30051357 ns
    check_edges(1, '0', '0', '0', x"B1", '1', '1', "T5: start bit of byte 0");
    -- first bit read at 30077397 ns, last bit at 32264757 ns
    take_text("99" & CR & LF, bit_time_19200_tb_c, "T5: byte 0");
    -- rising edge at 32316836 ns, now 32316837 ns
    wait_edges(bit_time_19200_tb_c);
    -- first start bit at 32316839 ns, start bit of the "A" at 32837639 ns
    send_text("RA", bit_time_19200_tb_c);
    -- rising edge at 33384460 ns, now 33384461 ns
    wait_edges(68353);
    -- rising edge at 33384468 ns, check at 33384469 ns
    check_edges(1, '1', '0', '0', x"03", '1', '1', "T5: before byte 1");
    -- rising edge at 33384476 ns, check at 33384477 ns
    check_edges(1, '0', '0', '0', x"03", '1', '1', "T5: start bit of byte 1");
    -- first bit read at 33410517 ns, last bit at 35597877 ns
    take_text("47" & CR & LF, bit_time_19200_tb_c, "T5: byte 1");
    -- rising edge at 35649956 ns, now 35649957 ns
    wait_edges(bit_time_19200_tb_c);
    -- first start bit at 35649959 ns, start bit of the "B" at 36170759 ns
    send_text("RB", bit_time_19200_tb_c);
    -- rising edge at 36717580 ns, now 36717581 ns
    wait_edges(68353);
    -- rising edge at 36717588 ns, check at 36717589 ns
    check_edges(1, '1', '0', '0', x"C7", '1', '1', "T5: before byte 2");
    -- rising edge at 36717596 ns, check at 36717597 ns
    check_edges(1, '0', '0', '0', x"C7", '1', '1', "T5: start bit of byte 2");
    -- first bit read at 36743637 ns, last bit at 38930997 ns
    take_text("00" & CR & LF, bit_time_19200_tb_c, "T5: byte 2");
    -- rising edge at 38983076 ns, now 38983077 ns
    wait_edges(bit_time_19200_tb_c);
    -- first start bit at 38983079 ns, start bit of the "C" at 39503879 ns
    send_text("RC", bit_time_19200_tb_c);
    -- rising edge at 40050700 ns, now 40050701 ns
    wait_edges(68353);
    -- rising edge at 40050708 ns, check at 40050709 ns
    check_edges(1, '1', '0', '0', x"B1", '1', '1', "T5: before byte 3");
    -- rising edge at 40050716 ns, check at 40050717 ns
    check_edges(1, '0', '0', '0', x"B1", '1', '1', "T5: start bit of byte 3");
    -- first bit read at 40076757 ns, last bit at 42264117 ns
    take_text("00" & CR & LF, bit_time_19200_tb_c, "T5: byte 3");
    check_count(1308535, 0, 2224, "T5"); -- still 42264117 ns

    -- T6: rejected write
    -- Does: "W9" at 19200 baud, from 42316199 ns on: a write to address
    -- 9, which is read only. E = 43331812 ns.
    -- Expects: one error pulse after E, for one clock period. One
    -- rising edge before it test_o is '1': it shows the valid pulse of
    -- the receiver. No reply: nothing on the line since T5. 2299
    -- changes of the sine, still one sample every 1953 clock periods.
    -- Why: err_o of the Registers reaches its pin. A rejected command
    -- gets no reply from this block.
    -- Finds: err_o OPEN.
    -- rising edge at 42316196 ns, now 42316197 ns
    wait_edges(bit_time_19200_tb_c);
    -- first start bit at 42316199 ns, start bit of the "9" at 42836999 ns
    send_text("W9", bit_time_19200_tb_c);
    -- rising edge at 43331796 ns, now 43331797 ns
    wait_edges(61850);
    -- rising edge at 43331804 ns, check at 43331805 ns
    check_edges(1, '1', '1', '0', x"26", '1', '1',
                "T6: before the error pulse");
    -- rising edge at 43331812 ns, check at 43331813 ns
    check_edges(1, '1', '0', '1', x"26", '1', '1', "T6: error pulse");
    -- rising edges 43331820 to 43331844 ns, checks
    -- 43331821 to 43331845 ns
    check_edges(1 + margin_c, '1', '0', '0', x"26", '1', '1',
                "T6: after the error pulse");
    -- rising edge at 43436004 ns, now 43436005 ns
    wait_edges(2 * bit_time_19200_tb_c);
    check_count(1308535, 1, 2299, "T6"); -- still 43436005 ns

    -- T7: amplitude write
    -- Does: "W00A" at 19200 baud, from 43488087 ns on. CTRL becomes
    -- x"0A": 19200 baud, 1 kHz, half amplitude. E = 45545300 ns.
    -- Expects: sine_value_o is x"B1" after E and x"58", its half, after
    -- E + 1, at once with CTRL. No reply. One rising edge before E
    -- test_o is '1', the valid pulse of the receiver.
    -- Why: the amplitude bit reaches sine_gen and acts at once, the
    -- frequency bit goes back to 1 kHz. In x"0A" the amplitude bit
    -- differs from the frequency bit and from bit 0, and the baud bit
    -- from the frequency bit.
    -- Finds: the amplitude bit of sine_gen tied to '0' or taken from
    -- bit 0.
    -- rising edge at 43488084 ns, now 43488085 ns
    wait_edges(bit_time_19200_tb_c);
    -- first start bit at 43488087 ns, start bit of the "A" at 45050487 ns
    send_text("W00A", bit_time_19200_tb_c);
    -- rising edge at 45545292 ns, now 45545293 ns
    wait_edges(61851);
    -- rising edge at 45545300 ns (E), check at 45545301 ns
    check_edges(1, '1', '0', '0', x"B1", '1', '1', "T7: before the write");
    -- rising edges 45545308 to 45545324 ns, checks
    -- 45545309 to 45545325 ns
    check_edges(margin_c, '1', '0', '0', x"58", '1', '1',
                "T7: after the write");

    -- T8: picture of the fourth frame
    -- Does: nothing. It waits for line 368 of the fourth frame, which
    -- begins after 62176044 ns.
    -- Expects: the curve is on the lines 113 to 367 of a frame, a pixel
    -- is 5 clock periods long. Frame 1 has 1910 curve pixels (1 kHz,
    -- full amplitude), the frames 2 and 3 have 3180 each (2 kHz, full),
    -- frame 4 has 1274 (1 kHz, half): 47720 clock periods. HSYNC is
    -- low for 480 clock periods in every line: 932640. Three VSYNC
    -- pulses of 8000: 24000. Nothing on the line since T5. 2967
    -- changes of the sine: the change by the amplitude bit in T7, then
    -- one sample every 3906 clock periods after the sample that ran at
    -- the write.
    -- Why: the two bits of CTRL reach vga_image too. CTRL changed only
    -- between line 367 of one frame and line 113 of the next: to x"06"
    -- in frame 1 after 15000284 ns, to x"0A" in frame 3 after
    -- 45545300 ns. So each frame shows one state.
    -- Finds: black not joined to vga_image; the two bits of vga_image
    -- swapped; the frequency bit or the amplitude bit of vga_image tied
    -- to '0' or taken from the baud bit; the frequency bit of sine_gen
    -- taken from the baud bit.
    -- rising edge at 62176052 ns, now 62176053 ns
    wait_edges(2078841);
    check_count(1308535, 1, 2967, "T8");
    check_picture(932640, 24000, 47720, "T8");

    -- T9: reset in a run
    -- Does: "R0" at 19200 baud, from 62176055 ns on. The start bit of
    -- the reply begins after 63226316 ns. Button on at 63226317 ns,
    -- off at 63226319 ns: 2 ns, with no edge of the clock in between.
    -- Then "R0" and "R8" at 9600 baud.
    -- Expects: at 63226318 ns, at once: the line '1', no test pulse, no
    -- error pulse, sine_value_o x"80", both syncs '1'. The cut start bit
    -- is not counted, no rising edge reads it. After the reset "R0"
    -- gives "00" CR LF at 9600 baud and "R8" gives "00" CR LF: no
    -- period is stored. Line low for 703134 clock periods more:
    -- two times 27 '0' bits of 13021.
    -- Why: rst_sync sets the reset of all blocks without an edge of the
    -- clock, and every block gets it. x"80" is sample 0 at full
    -- amplitude: the sample counter and CTRL are both reset. The command
    -- and the reply at 9600 baud show the reset of the baud bit too.
    -- Finds: per_hold never reset; the baud bit taken from the frequency
    -- bit: then the UART is at 9600 baud since T7 and does not take the
    -- first "R0".
    -- first start bit at 62176055 ns, start bit of the "0" at 62696855 ns
    send_text("R0", bit_time_19200_tb_c);
    -- rising edge at 63226300 ns, now 63226301 ns
    wait_edges(66181);
    -- rising edge at 63226308 ns, check at 63226309 ns
    check_edges(1, '1', '0', '0', x"00", '0', '1', "T9: before the reply");
    -- rising edge at 63226316 ns, check at 63226317 ns
    check_edges(1, '0', '0', '0', x"00", '0', '1', "T9: before the reset");
    rst_s <= '1';
    WAIT FOR settle_c; -- 63226318 ns, no rising edge since the reset
    check_outputs('1', '0', '0', x"80", '1', '1', "T9: reset at once");
    WAIT FOR settle_c; -- 63226319 ns, 1 ns before the falling edge
    rst_s <= '0';
    -- rising edge at 63330484 ns, now 63330485 ns
    wait_edges(bit_time_9600_tb_c);
    -- first start bit at 63330487 ns, start bit of the "0" at 64372167 ns
    send_text("R0", bit_time_9600_tb_c);
    -- rising edge at 65413852 ns, now 65413853 ns
    wait_edges(130211);
    -- rising edge at 65413860 ns, check at 65413861 ns
    check_edges(1, '1', '0', '0', x"F5", '1', '1', "T9: before CTRL");
    -- rising edge at 65413868 ns, check at 65413869 ns
    check_edges(1, '0', '0', '0', x"F5", '1', '1', "T9: start bit of CTRL");
    -- first bit read at 65465949 ns, last bit at 69841005 ns
    take_text("00" & CR & LF, bit_time_9600_tb_c, "T9: CTRL");
    -- rising edge at 69945172 ns, now 69945173 ns
    wait_edges(bit_time_9600_tb_c);
    -- first start bit at 69945175 ns, start bit of the "8" at 70986855 ns
    send_text("R8", bit_time_9600_tb_c);
    -- rising edge at 72080604 ns, now 72080605 ns
    wait_edges(136719);
    -- rising edge at 72080612 ns, check at 72080613 ns
    check_edges(1, '1', '0', '0', x"16", '1', '1', "T9: before STATUS");
    -- rising edge at 72080620 ns, check at 72080621 ns
    check_edges(1, '0', '0', '0', x"16", '1', '1', "T9: start bit of STATUS");
    -- first bit read at 72132701 ns, last bit at 76507757 ns
    take_text("00" & CR & LF, bit_time_9600_tb_c, "T9: STATUS");
    check_count(2011669, 1, 3427, "T9"); -- still 76507757 ns

    -- Result, still at 76507757 ns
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

