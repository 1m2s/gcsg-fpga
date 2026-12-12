--! @file  tb_gcsg_top.vhd
--! @brief  Self-checking testbench of the top level
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;
  USE ieee.numeric_std.ALL;
LIBRARY work;
  USE work.gcsg_pkg.ALL;

--! @brief Testbench has no ports
ENTITY tb_gcsg_top_e IS
END tb_gcsg_top_e;

--! @brief Clock, pendulum, PC, pin counters and checks for gcsg_top_e
ARCHITECTURE tb_gcsg_top_a OF tb_gcsg_top_e IS

  CONSTANT clk_period_c : time := 8 ns; --! 125 MHz
  CONSTANT settle_c : time := 1 ns; --! wait before a check
  CONSTANT deb_tb_c : positive := 10; --! small debounce time for the test
  CONSTANT us_div_tb_c : positive := 5; --! small divider for the test
  CONSTANT timeout_tb_c : period_t := x"0000100"; --! small limit, 100 us
  --
  --! expected clock periods of one bit at 9600 baud: 16 baud ticks of 814
  CONSTANT bit_time_9600_tb_c : positive := 13024;
  --! expected clock periods of one bit at 19200 baud: 16 baud ticks of 407
  CONSTANT bit_time_19200_tb_c : positive := 6512;
  --! clock periods for which one passage blocks the beam
  CONSTANT blocked_time_tb_c : positive := 20;
  --! clock periods from the start of one passage to the start of the next
  CONSTANT passage_time_tb_c : positive := 183;
  CONSTANT margin_c : positive := 3; --! extra rising edges after an event

  SIGNAL clk_s : std_logic := '0'; --! clock
  SIGNAL rst_s : std_logic := '1'; --! reset button, wire for rst_i
  SIGNAL sensor_s : std_logic := '0'; --! light gate, wire for sens_i
  SIGNAL pc_line_s : std_logic := '1'; --! line from the PC, for rx_line_i
  SIGNAL fpga_line_s : std_logic; --! line to the PC, wire for tx_line_o
  SIGNAL baud_pulse_s : std_logic; --! wire for baud_tick_o
  SIGNAL sample_value_s : sine_value_t; --! wire for sine_value_o
  SIGNAL hsync_pin_s : std_logic; --! wire for hsync_n_o
  SIGNAL vsync_pin_s : std_logic; --! wire for vsync_n_o
  SIGNAL red_value_s : vga_red_t; --! wire for red_o
  SIGNAL green_value_s : vga_green_t; --! wire for green_o
  SIGNAL blue_value_s : vga_blue_t; --! wire for blue_o
  --
  --! clock periods with the line to the PC at '0' since 0 ns
  SIGNAL line_low_count_s : natural := 0;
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
  -- pass_s, baud_select_s and black_s are names in gcsg_top, tx_line_s,
  -- baud_tick_s and sine_value_s are names in its blocks.

  --! @brief Puts the DUT into the tb with a small debounce time, a small
  --! divider and a small limit
  dut : gcsg_top_e
    GENERIC MAP(
      deb_cycles_g => deb_tb_c,
      us_div_g => us_div_tb_c,
      timeout_bcd_g => timeout_tb_c
    )
    PORT MAP(
      clk_i => clk_s,
      rst_i => rst_s,
      sens_i => sensor_s,
      rx_line_i => pc_line_s,
      tx_line_o => fpga_line_s,
      baud_tick_o => baud_pulse_s,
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

  --! @brief Counts the rising edges at which tx_line_o, hsync_n_o and
  --! vsync_n_o are read as '0', at which green_o is read with the green
  --! of the curve, and at which sine_value_o is read with another value
  --! than at the rising edge before. One counter for each.
  count_p : PROCESS(clk_s)
  BEGIN
    IF (clk_s'event AND clk_s = '1') THEN
      IF (fpga_line_s = '0') THEN
        line_low_count_s <= line_low_count_s + 1;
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

    --! @brief Checks the line, the baud tick, the sine value and the two
    --! syncs now, one check per output
    PROCEDURE check_outputs (line_i : IN std_logic; baud_i : IN std_logic;
      sine_i : IN sine_value_t; hsync_i : IN std_logic;
      vsync_i : IN std_logic; msg_i : IN string) IS
    BEGIN
      check(fpga_line_s = line_i, msg_i & ": tx_line_o");
      check(baud_pulse_s = baud_i, msg_i & ": baud_tick_o");
      check(sample_value_s = sine_i, msg_i & ": sine_value_o");
      check(hsync_pin_s = hsync_i, msg_i & ": hsync_n_o");
      check(vsync_pin_s = vsync_i, msg_i & ": vsync_n_o");
    END PROCEDURE check_outputs;

    --! @brief Does these five checks after each of n_i rising edges
    PROCEDURE check_edges (n_i : IN positive; line_i : IN std_logic;
      baud_i : IN std_logic; sine_i : IN sine_value_t;
      hsync_i : IN std_logic; vsync_i : IN std_logic; msg_i : IN string) IS
    BEGIN
      FOR i IN 1 TO n_i LOOP
        WAIT UNTIL clk_s = '1';
        WAIT FOR settle_c;
        check_outputs(line_i, baud_i, sine_i, hsync_i, vsync_i, msg_i);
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

    --! @brief Checks the counts of the line and of the sine since 0 ns,
    --! one check per count
    PROCEDURE check_count (line_count_i : IN natural;
      change_count_i : IN natural; msg_i : IN string) IS
    BEGIN
      check(line_low_count_s = line_count_i, msg_i & ": line low");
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

    --! @brief Plays the pendulum: sets sens_i to '1' 2 ns after the call,
    --! for blocked_time_tb_c clock periods. The procedure returns at
    --! once, sens_i goes back to '0' later by itself.
    PROCEDURE send_passage IS
    BEGIN
      WAIT FOR clk_period_c / 4;
      sensor_s <= '1', '0' AFTER blocked_time_tb_c * clk_period_c;
    END PROCEDURE send_passage;

    --! @brief Plays the PC: puts the characters of text_i on rx_line_i,
    --! one frame after the other without a gap. A frame is the start
    --! bit, the 8 data bits with bit 0 first and the stop bit. One bit is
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
          to_unsigned(character'pos(text_i(i)), uart_data_bits_c));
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

    --! @brief Plays the PC: reads the characters of text_i from tx_line_o
    --! and checks them, one check per character: start bit '0', the 8
    --! data bits, stop bit '1'. It is called 1 ns after the rising edge
    --! at which the first start bit begins. The first bit is read half a
    --! bit later, each other bit bit_time_i clock periods after the bit
    --! before. The procedure ends in the middle of the last stop bit.
    PROCEDURE take_text (text_i : IN string; bit_time_i : IN positive;
      msg_i : IN string) IS
      --! the frame as it is read: bit 0 is the start bit, the highest
      --! bit is the stop bit
      VARIABLE frame_v : std_logic_vector(uart_data_bits_c + 1 DOWNTO 0);
      VARIABLE byte_v : uart_byte_t; --! one expected character as 8 bits
    BEGIN
      FOR i IN text_i'range LOOP
        -- to the middle of the start bit
        wait_edges(bit_time_i / 2);
        frame_v(0) := fpga_line_s;
        FOR bit_nr IN 1 TO uart_data_bits_c + 1 LOOP
          wait_edges(bit_time_i);
          frame_v(bit_nr) := fpga_line_s;
        END LOOP;
        -- the number of the character in the ASCII table, as 8 bits
        byte_v := std_logic_vector(
          to_unsigned(character'pos(text_i(i)), uart_data_bits_c));
        check(frame_v = '1' & byte_v & '0',
              msg_i & ": character " & integer'image(i) & ": tx_line_o");
        IF (i /= text_i'high) THEN
          -- to the end of the stop bit, the next start bit begins there
          wait_edges(bit_time_i / 2);
        END IF;
      END LOOP;
    END PROCEDURE take_text;

  BEGIN

    -- Times are for clk_period_c = 8 ns, deb_tb_c = 10, us_div_tb_c = 5,
    -- a limit of 0000100 and margin_c = 3.
    -- Rising edges: 4, 12, 20, ... ns. A check is 1 ns after its edge.
    -- sens_i and rx_line_i change 3 ns after a rising edge.
    -- The ten blocks have their own testbenches. This testbench looks
    -- for wiring faults in gcsg_top: a port on the wrong signal, an
    -- output left open, a reset or a generic that is not passed on. It
    -- sees only the pins. send_passage plays the pendulum, send_text and
    -- take_text play the PC.
    -- "After the rising edge at x": the pin has the new value from this
    -- edge on.
    -- The debounce time, the microsecond and the limit are small
    -- (generics). The UART, the sine and the picture have no generics,
    -- their times are real: one bit is 13024 clock periods at 9600 baud
    -- and 6512 at 19200 baud, one sample 3906 at 1 kHz and 1953 at
    -- 2 kHz, one line 4000, one frame 2100000 (16.8 ms).
    -- A message to the PC starts at once, between two baud ticks, so its
    -- first start bit is not a whole bit long (UT1). take_text reads a
    -- bit every bit_time_i clock periods, so the bits after the first
    -- start bit are read up to 1/16 bit beside their middle.
    -- A command ends with CR only: an LF after a baud write would come
    -- at the old rate. E = the rising edge that reads the valid pulse of
    -- the CR. It is 9.5 bit times after the rising edge before the start
    -- bit of the CR, less 2 to 5 clock periods here: the receiver counts
    -- baud ticks (tb_uart_rx). CTRL is new after E + 2. The start bit of
    -- the reply begins after E + 5 for a write and after E + 4 for a
    -- read or a rejected command, inside the stop bit of the CR. The
    -- next command is sent only after the reply has ended.
    -- A start bit is checked at two rising edges: the last one before it
    -- and the first one of it. take_text follows at once.
    -- CTRL: bit 1 is the baud rate, bit 2 the frequency, bit 3 the
    -- amplitude. Its three states in this run are 0000 after the reset,
    -- 0110 after T4 and 1010 after T6: every two of the three bits
    -- differ in one of the states.
    -- count_p counts from 0 ns, a reset does not clear the counts: the
    -- clock periods with the line to the PC at '0', the changes of
    -- sine_value_o, the clock periods with HSYNC low, with VSYNC low and
    -- with the green of the curve. The line count guards the stretches
    -- without a check: no bit that was not expected.
    -- The picture: the curve is on the lines 113 to 367 of a frame, a
    -- pixel is 5 clock periods long. CTRL changes only between line 367
    -- of one frame and line 113 of the next, so each of the three frames
    -- shows one state. HSYNC is low for 480 clock periods in every line,
    -- VSYNC for 8000 in every frame.
    -- Time comments: first the rising edge, then the action.

    -- T1: reset
    -- Does: the button is pressed from 0 ns to 23 ns. Nothing is sent.
    -- Expects: the line to the PC '1', no baud tick, sine_value_o x"80",
    -- both syncs '1' at the rising edges 4, 12 and 20 ns. All colours 0
    -- at 21 ns.
    -- Why: every later test starts from this known state. A pin that is
    -- not joined to its block is 'U' here. The colours are checked only
    -- here: later only the green of the curve is counted.
    -- Finds: an output OPEN; the button or rst_sync_s not joined to
    -- rst_sync; uart_top or sine_gen never reset; the line and the baud
    -- tick swapped; the amplitude bit of sine_gen tied to '1'.
    -- rising edges 4 to 20 ns, checks 5 to 21 ns
    check_edges(3, '1', '0', x"80", '1', '1', "T1: during the reset");
    check_colour(0, 0, 0, "T1: during the reset"); -- still 21 ns
    WAIT FOR clk_period_c / 4; -- rising edge at 20 ns, now 23 ns
    rst_s <= '0';

    -- T2: start after the reset
    -- Does: nothing. The button was released at 23 ns.
    -- Expects: the reset values at the rising edges 28 and 36 ns too.
    -- The first baud tick after 44 ns, for one clock period. HSYNC low
    -- after 26292 ns. Sample 1, x"99", after 31292 ns.
    -- Why: rst_sync holds the reset for two more rising edges, then all
    -- blocks start together. The baud generator, the VGA timing and the
    -- sine generator run by themselves: their first event shows the
    -- rising edge at which their reset ended. It is 16 ns later than in
    -- tb_vga_sync (26276 ns) and in tb_sine_gen (31276 ns).
    -- Finds: uart_top, vga_sync or sine_gen reset by the button and not
    -- by rst_sync_s; vga_sync never reset; HSYNC and VSYNC swapped.
    -- rising edges 28 and 36 ns, checks 29 and 37 ns
    check_edges(2, '1', '0', x"80", '1', '1', "T2: before the baud tick");
    -- rising edge at 44 ns, check at 45 ns
    check_edges(1, '1', '1', x"80", '1', '1', "T2: first baud tick");
    -- rising edges 52 to 76 ns, checks 53 to 77 ns
    check_edges(1 + margin_c, '1', '0', x"80", '1', '1',
                "T2: after the baud tick");
    wait_edges(3278 - margin_c); -- rising edge at 26276 ns, now 26277 ns
    -- rising edge at 26284 ns, check at 26285 ns
    check_edges(1, '1', '0', x"80", '1', '1', "T2: before HSYNC");
    -- rising edge at 26292 ns, check at 26293 ns
    check_edges(1, '1', '0', x"80", '0', '1', "T2: HSYNC low");
    wait_edges(623); -- rising edge at 31276 ns, now 31277 ns
    -- rising edge at 31284 ns, check at 31285 ns
    check_edges(1, '1', '0', x"80", '1', '1', "T2: sample 0");
    -- rising edge at 31292 ns, check at 31293 ns
    check_edges(1, '1', '0', x"99", '1', '1', "T2: sample 1");

    -- T3: pendulum, a period and a timeout
    -- Does: four passages, 183 clock periods apart. Each one blocks the
    -- beam for 20 clock periods: sens_i '1' at 31303, 32767, 34231 and
    -- 35695 ns. Then no passage.
    -- Expects: the first passage is not counted. From passage 1 to
    -- passage 3 are N = 366 clock periods, (366 - 1) / 5 = 73:
    -- "P0000073" CR LF at 9600 baud. Its start bit begins after
    -- 35844 ns, 19 rising edges after the one before the last passage.
    -- After it no passage for 500 clock periods, the limit: "T" CR LF
    -- behind P, its start bit begins after 10451844 ns. Line low for
    -- 1080564 clock periods: the 64 '0' bits of P and the 19 of T, 13024
    -- each, less 428 for the short start bits. 432 samples of the sine.
    -- The first frame has 1910 curve pixels (1 kHz, full amplitude):
    -- 9550 clock periods. 422 lines of HSYNC, no VSYNC yet.
    -- Why: the professor's focus. The period and the timeout reach the
    -- PC (P06, P08) through sens_in, per_meas, tx_seq and uart_top, with
    -- the three small generics, after a reset and without a command.
    -- 365 / 5 has no remainder: one clock period less gives 72. A
    -- message takes 10.4 ms and this period 3 us, so only one period is
    -- sent: tx_seq reads period_i while it sends.
    -- Finds: a generic not passed on, or two generics crossed; sens_i or
    -- pass_s not joined; per_valid and timeout swapped, or both from one
    -- signal; the period not joined; the byte of the transmitter from
    -- the receiver; the start pulse or the done pulse from a wrong
    -- signal; the baud bit tied to '1'; the frequency bit of sine_gen
    -- tied to '1'; black not joined to vga_image; a bit of vga_image
    -- tied to '1'.
    wait_edges(1); -- rising edge at 31300 ns, now 31301 ns
    send_passage; -- not counted: rising edge at 31300 ns, '1' at 31303 ns
    wait_edges(passage_time_tb_c); -- rising edge at 32764 ns, now 32765 ns
    send_passage; -- passage 1: rising edge at 32764 ns, '1' at 32767 ns
    wait_edges(passage_time_tb_c); -- rising edge at 34228 ns, now 34229 ns
    send_passage; -- passage 2: rising edge at 34228 ns, '1' at 34231 ns
    wait_edges(passage_time_tb_c); -- rising edge at 35692 ns, now 35693 ns
    send_passage; -- passage 3: rising edge at 35692 ns, '1' at 35695 ns
    wait_edges(17); -- rising edge at 35828 ns, now 35829 ns
    -- rising edge at 35836 ns, check at 35837 ns
    check_edges(1, '1', '0', x"99", '1', '1', "T3: before P");
    -- rising edge at 35844 ns, check at 35845 ns
    check_edges(1, '0', '0', x"99", '1', '1', "T3: start bit of P");
    -- first bit read at 87941 ns, last bit at 10402949 ns
    take_text("P0000073" & CR & LF, bit_time_9600_tb_c, "T3: P");
    -- the first start bit of P was 403 clock periods short, and T starts
    -- 3 clock periods after the last stop bit of P
    -- rising edge at 10451828 ns, now 10451829 ns
    wait_edges(bit_time_9600_tb_c / 2 - 402);
    -- rising edge at 10451836 ns, check at 10451837 ns
    check_edges(1, '1', '0', x"B1", '1', '1', "T3: before T");
    -- rising edge at 10451844 ns, check at 10451845 ns
    check_edges(1, '0', '0', x"B1", '1', '1', "T3: start bit of T");
    -- first bit read at 10503941 ns, last bit at 13525509 ns
    take_text("T" & CR & LF, bit_time_9600_tb_c, "T3: T");
    check_count(1080564, 432, "T3"); -- still 13525509 ns
    check_picture(202560, 0, 9550, "T3");

    -- T4: baud write
    -- Does: the PC sends "W0106" CR at 9600 baud, from 13629703 ns on.
    -- CTRL becomes 0110: 19200 baud, 2 kHz, full amplitude. E =
    -- 19829108 ns. CTRL is new after 19829124 ns, in line 94 of the
    -- second frame.
    -- Expects: the reply "W0106" CR LF at 19200 baud. Its start bit
    -- begins after 19829148 ns, E + 5. sine_value_o is still a full
    -- value, x"0B". Line low for 273893 clock periods more: the 42 '0'
    -- bits of the reply, 6512 each, and 389: the first start bit after
    -- a baud write is longer. 865 changes of the sine: one sample every
    -- 3906 clock periods until the write, then one every 1953.
    -- Why: a command goes through uart_top, cmd_dec and reg_file, its
    -- reply through tx_seq and uart_top (C08). The baud bit reaches
    -- uart_top: the reply comes at the new rate (U01, U08). The
    -- frequency bit reaches sine_gen (V04). In 0110 the baud bit and
    -- the frequency bit differ from the amplitude bit and from bit 0.
    -- Finds: rx_line_i, rx_data_s or rx_valid_s not joined to its
    -- block; the address and the value swapped at reg_file or in the
    -- reply; the write pulse not joined; the read value OPEN; the
    -- request and the write bit of the reply swapped, or the write bit
    -- tied to '0'; the baud bit tied to '0' or taken from the amplitude
    -- bit or from bit 0; the two bits of sine_gen swapped; the frequency
    -- bit of sine_gen tied to '0' or taken from bit 0; the amplitude bit
    -- of sine_gen from the baud bit.
    -- rising edge at 13629700 ns, now 13629701 ns
    wait_edges(bit_time_9600_tb_c);
    -- first start bit at 13629703 ns, start bit of the CR at 18839303 ns
    send_text("W0106" & CR, bit_time_9600_tb_c);
    -- rising edge at 19829132 ns, now 19829133 ns
    wait_edges(19 * bit_time_9600_tb_c / 2 + 1);
    -- rising edge at 19829140 ns, check at 19829141 ns
    check_edges(1, '1', '0', x"0B", '1', '1', "T4: before the reply");
    -- rising edge at 19829148 ns, check at 19829149 ns
    check_edges(1, '0', '0', x"0B", '1', '1', "T4: start bit");
    -- first bit read at 19855197 ns, last bit at 23449821 ns
    take_text("W0106" & CR & LF, bit_time_19200_tb_c, "T4: reply");
    check_count(1354457, 865, "T4"); -- still 23449821 ns

    -- T5: read
    -- Does: "R00" CR at 19200 baud, from 23501919 ns on. E =
    -- 25559668 ns.
    -- Expects: "R0047" CR LF at 19200 baud. Its start bit begins after
    -- 25559700 ns, E + 4. Line low for 279999 clock periods more: 43
    -- '0' bits. 1232 changes of the sine: 367 samples of 1953 more. The
    -- second frame has 3180 curve pixels (2 kHz, full amplitude):
    -- 9550 + 15900 = 25450. One VSYNC pulse. 911 lines of HSYNC and
    -- 260 clock periods of the next pulse: 437540.
    -- Why: the receiver works at 19200 baud. ID is the register with
    -- addr_ok '1' and writable '0', and its value x"47" comes only
    -- through the read value. The frequency bit reaches vga_image
    -- (V16): the picture shows two periods where it showed one.
    -- Finds: addr_ok and writable swapped, or addr_ok from writable;
    -- the read value or the reply value from the write value; the write
    -- bit of the reply tied to '1'; the acknowledge not joined; the two
    -- bits of vga_image swapped; the frequency bit of vga_image tied to
    -- '0'; the amplitude bit of vga_image from the baud bit.
    -- rising edge at 23501916 ns, now 23501917 ns
    wait_edges(bit_time_19200_tb_c);
    -- first start bit at 23501919 ns, start bit of the CR at 25064799 ns
    send_text("R00" & CR, bit_time_19200_tb_c);
    -- rising edge at 25559684 ns, now 25559685 ns
    wait_edges(19 * bit_time_19200_tb_c / 2 - 3);
    -- rising edge at 25559692 ns, check at 25559693 ns
    check_edges(1, '1', '0', x"FF", '1', '1', "T5: before the reply");
    -- rising edge at 25559700 ns, check at 25559701 ns
    check_edges(1, '0', '0', x"FF", '1', '1', "T5: start bit");
    -- first bit read at 25585749 ns, last bit at 29180373 ns
    take_text("R0047" & CR & LF, bit_time_19200_tb_c, "T5: reply");
    check_count(1634456, 1232, "T5"); -- still 29180373 ns
    check_picture(437540, 8000, 25450, "T5");

    -- T6: amplitude write
    -- Does: "W010A" CR at 19200 baud, from 29232471 ns on. CTRL becomes
    -- 1010: 19200 baud, 1 kHz, half amplitude. E = 32332148 ns. CTRL is
    -- new after 32332164 ns, in line 485 of the second frame.
    -- Expects: sine_value_o is x"0B" after E + 1 and x"05", its half,
    -- after E + 2, at once with CTRL. The reply "W010A" CR LF at 19200
    -- baud, its start bit begins after 32332188 ns, E + 5. Line low for
    -- 286510 clock periods more: 44 '0' bits. 1551 changes of the sine:
    -- 1434 samples until the write, the change by the amplitude bit,
    -- then 116 samples: the one that runs at the write keeps its 1953
    -- clock periods, the next ones have 3906.
    -- Why: the amplitude bit reaches sine_gen and acts at once, the
    -- frequency bit goes back to 1 kHz (V04). In 1010 the amplitude bit
    -- differs from the frequency bit and from bit 0, and the baud bit
    -- from the frequency bit.
    -- Finds: the baud bit from the frequency bit; the amplitude bit of
    -- sine_gen tied to '0' or taken from bit 0; the frequency bit of
    -- sine_gen from the baud bit; the write pulse of reg_file taken
    -- from the request, so that CTRL is new one clock period late.
    -- rising edge at 29232468 ns, now 29232469 ns
    wait_edges(bit_time_19200_tb_c);
    -- first start bit at 29232471 ns, start bit of the CR at 31837271 ns
    send_text("W010A" & CR, bit_time_19200_tb_c);
    -- rising edge at 32332148 ns (E), now 32332149 ns
    wait_edges(19 * bit_time_19200_tb_c / 2 - 4);
    -- rising edge at 32332156 ns, check at 32332157 ns
    check_edges(1, '1', '0', x"0B", '1', '1', "T6: before the write");
    -- rising edges 32332164 to 32332180 ns, checks 32332165 to
    -- 32332181 ns
    check_edges(3, '1', '0', x"05", '1', '1', "T6: after the write");
    -- rising edge at 32332188 ns, check at 32332189 ns
    check_edges(1, '0', '0', x"05", '1', '1', "T6: start bit");
    -- first bit read at 32358237 ns, last bit at 35952861 ns
    take_text("W010A" & CR & LF, bit_time_19200_tb_c, "T6: reply");
    check_count(1920966, 1551, "T6"); -- still 35952861 ns

    -- T7: rejected write
    -- Does: "W0000" CR at 19200 baud, from 36004959 ns on: a write to
    -- ID, which is read only. E = 39104628 ns.
    -- Expects: "E6" CR LF, its start bit begins after 39104660 ns,
    -- E + 4. sine_value_o x"1C", the half of x"39". Line low for 156277
    -- clock periods more: 24 '0' bits. 1718 changes of the sine: 167
    -- samples of 3906 more.
    -- Why: a rejected command gets a reply too (C08). The error code
    -- reaches tx_seq, writable_o reaches cmd_dec.
    -- Finds: writable tied to '1' or taken from addr_ok; the error code
    -- not joined to tx_seq.
    -- rising edge at 36004956 ns, now 36004957 ns
    wait_edges(bit_time_19200_tb_c);
    -- first start bit at 36004959 ns, start bit of the CR at 38609759 ns
    send_text("W0000" & CR, bit_time_19200_tb_c);
    -- rising edge at 39104644 ns, now 39104645 ns
    wait_edges(19 * bit_time_19200_tb_c / 2 - 3);
    -- rising edge at 39104652 ns, check at 39104653 ns
    check_edges(1, '1', '0', x"1C", '1', '1', "T7: before the reply");
    -- rising edge at 39104660 ns, check at 39104661 ns
    check_edges(1, '0', '0', x"1C", '1', '1', "T7: start bit");
    -- first bit read at 39130709 ns, last bit at 41162453 ns
    take_text("E6" & CR & LF, bit_time_19200_tb_c, "T7: reply");
    check_count(2077243, 1718, "T7"); -- still 41162453 ns

    -- T8: picture of the third frame
    -- Does: nothing. It waits for line 368 of the third frame, which
    -- begins after 45376044 ns.
    -- Expects: the third frame has 1274 curve pixels (1 kHz, half
    -- amplitude): 25450 + 6370 = 31820. 1418 lines of HSYNC: 680640.
    -- Two VSYNC pulses: 16000. Nothing on the line since T7. 1853
    -- changes of the sine: 135 samples more.
    -- Why: the amplitude bit reaches vga_image, and its frequency bit
    -- goes back to '0' (V16). The sync pins run on through all frames.
    -- Finds: the amplitude bit of vga_image tied to '0'; the frequency
    -- bit of vga_image from the baud bit.
    wait_edges(526700); -- rising edge at 45376052 ns, now 45376053 ns
    check_count(2077243, 1853, "T8");
    check_picture(680640, 16000, 31820, "T8");

    -- T9: reset in a run
    -- Does: E = 45402452 ns, in pixel 660 of line 368: HSYNC is low,
    -- sine_value_o is x"13", the half of x"26", CTRL is 1010. Button on
    -- at 45402453 ns, off at 45402455 ns: 2 ns, with no edge of the
    -- clock in between.
    -- Expects: at 45402454 ns, at once: the line '1', no baud tick,
    -- sine_value_o x"80", both syncs '1'.
    -- Why: rst_sync sets the reset of all blocks without an edge of the
    -- clock. x"80" is sample 0 at full amplitude: the sample counter
    -- and CTRL are both reset.
    -- Finds: reg_file never reset.
    wait_edges(3299); -- rising edge at 45402444 ns, now 45402445 ns
    -- rising edge at 45402452 ns (E), check at 45402453 ns
    check_edges(1, '1', '0', x"13", '0', '1', "T9: before the reset");
    rst_s <= '1';
    WAIT FOR settle_c; -- 45402454 ns, no rising edge since the reset
    check_outputs('1', '0', x"80", '1', '1', "T9: reset at once");
    WAIT FOR settle_c; -- 45402455 ns, 1 ns before the falling edge
    rst_s <= '0';

    -- Result, still at 45402455 ns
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