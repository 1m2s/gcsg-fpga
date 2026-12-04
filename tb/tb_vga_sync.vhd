--! @file  tb_vga_sync.vhd
--! @brief  Self-checking testbench of the VGA timing block
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;
LIBRARY work;
  USE work.gcsg_pkg.ALL;

--! @brief Testbench has no ports
ENTITY tb_vga_sync_e IS
END tb_vga_sync_e;

--! @brief Clock, stimulus, sync counters and checks for vga_sync_e
ARCHITECTURE tb_vga_sync_a OF tb_vga_sync_e IS

  CONSTANT clk_period_c : time := 8 ns; --! 125 MHz
  CONSTANT settle_c : time := 1 ns; --! wait before a check
  CONSTANT pixel_div_tb_c : positive := 5; --! clock periods of one pixel
  CONSTANT line_pixels_tb_c : positive := 800; --! pixels of one line
  CONSTANT frame_lines_tb_c : positive := 525; --! lines of one frame
  CONSTANT visible_pixels_tb_c : positive := 640; --! visible pixels
  CONSTANT visible_lines_tb_c : positive := 480; --! visible lines
  CONSTANT hsync_first_tb_c : positive := 656; --! first pixel of HSYNC
  CONSTANT hsync_last_tb_c : positive := 751; --! last pixel of HSYNC
  CONSTANT vsync_first_tb_c : positive := 490; --! first line of VSYNC
  CONSTANT vsync_last_tb_c : positive := 491; --! last line of VSYNC
  --
  --! clock periods of one line, 4000
  CONSTANT line_time_tb_c : positive := pixel_div_tb_c * line_pixels_tb_c;
  --! pixel of the reset in T9, inside the HSYNC pulse
  CONSTANT reset_pixel_tb_c : positive := 700;

  SIGNAL clk_s : std_logic := '0'; --! clock
  SIGNAL rst_s : std_logic := '1'; --! reset
  SIGNAL hsync_pin_s : std_logic; --! wire for hsync_n_o
  SIGNAL vsync_pin_s : std_logic; --! wire for vsync_n_o
  SIGNAL blank_s : std_logic; --! wire for black_o
  SIGNAL line_number_s : vga_line_count_t; --! wire for line_count_o
  SIGNAL pixel_number_s : vga_pixel_count_t; --! wire for pixel_count_o
  --
  --! clock periods with HSYNC low since 0 ns
  SIGNAL hsync_low_count_s : natural := 0;
  --! clock periods with VSYNC low since 0 ns
  SIGNAL vsync_low_count_s : natural := 0;
  SIGNAL sim_end_s : std_logic := '0'; --! stops the clock

BEGIN

  -- The wires are not named like signals inside the dut: hsync_n_s,
  -- vsync_n_s, black_s, line_count_s and pixel_count_s are names in
  -- vga_sync.

  --! @brief Puts the DUT into the tb, it has no generics
  dut : vga_sync_e
    PORT MAP(
      clk_i => clk_s,
      rst_i => rst_s,
      hsync_n_o => hsync_pin_s,
      vsync_n_o => vsync_pin_s,
      black_o => blank_s,
      line_count_o => line_number_s,
      pixel_count_o => pixel_number_s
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

  --! @brief Counts the rising edges at which hsync_n_o is read as '0',
  --! and the rising edges at which vsync_n_o is read as '0'
  count_p : PROCESS(clk_s)
  BEGIN
    IF (clk_s'event AND clk_s = '1') THEN
      IF (hsync_pin_s = '0') THEN
        hsync_low_count_s <= hsync_low_count_s + 1;
      END IF;
      IF (vsync_pin_s = '0') THEN
        vsync_low_count_s <= vsync_low_count_s + 1;
      END IF;
    END IF;
  END PROCESS count_p;

  --! @brief Sets the reset and checks the timing outputs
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

    --! @brief Checks the five outputs now, one check per output
    PROCEDURE check_outputs (pixel_i : IN natural;
      line_i : IN natural; black_i : IN std_logic;
      hsync_i : IN std_logic; vsync_i : IN std_logic; msg_i : IN string) IS
    BEGIN
      check(pixel_number_s = pixel_i, msg_i & ": pixel_count_o");
      check(line_number_s = line_i, msg_i & ": line_count_o");
      check(blank_s = black_i, msg_i & ": black_o");
      check(hsync_pin_s = hsync_i, msg_i & ": hsync_n_o");
      check(vsync_pin_s = vsync_i, msg_i & ": vsync_n_o");
    END PROCEDURE check_outputs;

    --! @brief Does these five checks after each of n_i rising edges
    PROCEDURE check_edges (n_i : IN positive; pixel_i : IN natural;
      line_i : IN natural; black_i : IN std_logic;
      hsync_i : IN std_logic; vsync_i : IN std_logic; msg_i : IN string) IS
    BEGIN
      FOR i IN 1 TO n_i LOOP
        WAIT UNTIL clk_s = '1';
        WAIT FOR settle_c;
        check_outputs(pixel_i, line_i, black_i, hsync_i, vsync_i, msg_i);
      END LOOP;
    END PROCEDURE check_edges;

    --! @brief Checks the two counts since 0 ns, one check per count
    PROCEDURE check_count (hsync_count_i : IN natural;
      vsync_count_i : IN natural; msg_i : IN string) IS
    BEGIN
      check(hsync_low_count_s = hsync_count_i, msg_i & ": HSYNC low");
      check(vsync_low_count_s = vsync_count_i, msg_i & ": VSYNC low");
    END PROCEDURE check_count;

    --! @brief Waits for n_i rising edges and settle_c, without a check
    PROCEDURE wait_edges (n_i : IN positive) IS
    BEGIN
      FOR i IN 1 TO n_i LOOP
        WAIT UNTIL clk_s = '1';
      END LOOP;
      WAIT FOR settle_c;
    END PROCEDURE wait_edges;

  BEGIN

    -- Times are for clk_period_c = 8 ns.
    -- Rising edges: 4, 12, 20, ... ns. A check is 1 ns after its edge.
    -- The times are real, the dut has no generics. A pixel takes 5 clock
    -- periods, a line 4000, a frame 2100000 (16.8 ms).
    -- "Pixel p after x": pixel_count_o shows p from the rising edge x on.
    -- The first pixel step comes at the 6th rising edge after the reset:
    -- the divider starts at 4. Then pixel n of the frame, counted from
    -- the pixel 0 of line 0, comes after 68 + 40 * (n - 1) ns.
    -- black_o follows the counts at once. hsync_n_o and vsync_n_o come
    -- from flip-flops: they follow the counts one clock period later.
    -- A step is checked at two rising edges: the last one before it and
    -- the first one after it. A sync pulse is checked at the first rising
    -- edge of its first pixel or line and at the next one.
    -- The long stretches between two checks have no check. The counts
    -- guard them: count_p counts every clock period with HSYNC low and
    -- every clock period with VSYNC low, from 0 ns on. A reset does not
    -- clear the counts. HSYNC is low for 480 clock periods in every line,
    -- VSYNC for 8000 in every frame.
    -- Time comments: first the rising edge, then the action.

    -- T1: reset
    -- Does: reset is on from 0 ns to 23 ns.
    -- Expects: pixel 0, line 0, black_o '0', both syncs '1' at the
    -- rising edges 4, 12 and 20 ns.
    -- Why: every later test starts from this known state. An output that
    -- is not driven is 'U' here.
    -- Finds: a count reset to 1; a sync signal reset to '0' or not in
    -- the reset branch; black inverted, or the ELSE of black_p taken out;
    -- an output not driven.
    -- rising edges 4 to 20 ns, checks 5 to 21 ns
    check_edges(3, 0, 0, '0', '1', '1', "T1: during the reset");
    WAIT FOR clk_period_c / 4; -- rising edge at 20 ns, now 23 ns
    rst_s <= '0';

    -- T2: end of the visible pixels
    -- Does: nothing.
    -- Expects: pixel 639 at 25620 ns, black_o '0'. Pixel 640 after
    -- 25628 ns, black_o '1' at once with the count.
    -- Why: the first place where the time of the pixel pulse is checked:
    -- 6 rising edges for pixel 0 after the reset, then 5 for each pixel
    -- (VD5, 25 MHz). A boundary value (V03) of the visible area (VG03).
    -- black_o is combinational, it has no delay.
    -- Finds: the divider reset to 0 or not reset, loaded with 3 or
    -- counting by 2; the pixel pulse never set, never cleared or swapped;
    -- the pixel counter counting at every rising edge, without the pixel
    -- pulse or never; the line counting at every pixel pulse; > in place
    -- of >= for the pixel; black only from the line, or AND in place of
    -- OR; a sync signal high active; the divider or the visible pixels
    -- one off in the package.
    -- rising edge at 25612 ns, now 25613 ns
    wait_edges(pixel_div_tb_c * visible_pixels_tb_c - 1);
    -- rising edge at 25620 ns, check at 25621 ns: pixel 639
    check_edges(1, visible_pixels_tb_c - 1, 0, '0', '1', '1',
                "T2: last visible pixel");
    -- rising edge at 25628 ns, check at 25629 ns: pixel 640
    check_edges(1, visible_pixels_tb_c, 0, '1', '1', '1',
                "T2: first black pixel");

    -- T3: start of the HSYNC pulse
    -- Does: nothing.
    -- Expects: pixel 656 after 26268 ns, HSYNC '0' one clock period
    -- later, after 26276 ns.
    -- Why: the first pixel of the HSYNC pulse (VG02, V03). The flip-flop
    -- gives one clock period of delay.
    -- Finds: HSYNC from pixel 655 or 657, or from the line count; HSYNC
    -- without its flip-flop; HSYNC and VSYNC swapped; the reset of sync_p
    -- on the wrong level; the front porch one off in the package.
    -- rising edge at 26260 ns, now 26261 ns
    wait_edges(pixel_div_tb_c * (hsync_first_tb_c - visible_pixels_tb_c)
               - 1);
    -- rising edge at 26268 ns, check at 26269 ns: pixel 656, HSYNC '1'
    check_edges(1, hsync_first_tb_c, 0, '1', '1', '1',
                "T3: first HSYNC pixel");
    -- rising edge at 26276 ns, check at 26277 ns: HSYNC '0'
    check_edges(1, hsync_first_tb_c, 0, '1', '0', '1', "T3: HSYNC low");

    -- T4: end of the HSYNC pulse
    -- Does: nothing.
    -- Expects: pixel 752 after 30108 ns, HSYNC '1' one clock period
    -- later, after 30116 ns. HSYNC was low for 480 clock periods.
    -- Why: the last pixel of the HSYNC pulse (VG02, V03).
    -- Finds: HSYNC to pixel 750 or 752; the HSYNC width one off in the
    -- package.
    -- rising edge at 30100 ns, now 30101 ns
    wait_edges(pixel_div_tb_c * (hsync_last_tb_c + 1 - hsync_first_tb_c)
               - 2);
    -- rising edge at 30108 ns, check at 30109 ns: pixel 752, HSYNC '0'
    check_edges(1, hsync_last_tb_c + 1, 0, '1', '0', '1',
                "T4: first pixel after HSYNC");
    -- rising edge at 30116 ns, check at 30117 ns: HSYNC '1'
    check_edges(1, hsync_last_tb_c + 1, 0, '1', '1', '1', "T4: HSYNC high");

    -- T5: end of the visible lines
    -- Does: nothing.
    -- Expects: black_o '0' at pixel 0 of line 479, after 15328028 ns.
    -- black_o '1' at pixel 0 of line 480, after 15360028 ns.
    -- Why: a boundary value (V03) of the visible area (VG03). Pixel 0 is
    -- visible, so black_o comes only from the line.
    -- Finds: the pixel counter wrapping at 798 or to 1; the line
    -- counting without the pixel pulse, or never; > in place of >= for
    -- the line; black only from the pixel; line_count_o not driven; the
    -- back porch or the visible lines one off in the package. A pixel
    -- counter wrapping at 800 stops the simulation in the wait of this
    -- test.
    -- rising edge at 15328020 ns, now 15328021 ns
    wait_edges(line_time_tb_c * (visible_lines_tb_c - 1)
               - pixel_div_tb_c * (hsync_last_tb_c + 1) - 2);
    -- rising edge at 15328028 ns, check at 15328029 ns: line 479
    check_edges(1, 0, visible_lines_tb_c - 1, '0', '1', '1',
                "T5: last visible line");
    -- rising edge at 15360020 ns, now 15360021 ns
    wait_edges(line_time_tb_c - 1);
    -- rising edge at 15360028 ns, check at 15360029 ns: line 480
    check_edges(1, 0, visible_lines_tb_c, '1', '1', '1',
                "T5: first black line");

    -- T6: start of the VSYNC pulse
    -- Does: nothing.
    -- Expects: line 490 after 15680028 ns, VSYNC '0' one clock period
    -- later, after 15680036 ns. 490 lines of HSYNC: 235200 clock periods.
    -- Why: the first line of the VSYNC pulse (VG05, V03).
    -- Finds: VSYNC from line 489 or 491; VSYNC without its flip-flop;
    -- the line counting at pixel 798; the front porch of the frame one
    -- off in the package.
    -- rising edge at 15680020 ns, now 15680021 ns
    wait_edges(line_time_tb_c * (vsync_first_tb_c - visible_lines_tb_c)
               - 1);
    -- rising edge at 15680028 ns, check at 15680029 ns: VSYNC '1'
    check_edges(1, 0, vsync_first_tb_c, '1', '1', '1',
                "T6: first VSYNC line");
    -- rising edge at 15680036 ns, check at 15680037 ns: VSYNC '0'
    check_edges(1, 0, vsync_first_tb_c, '1', '1', '0', "T6: VSYNC low");
    check_count(235200, 0, "T6");

    -- T7: end of the VSYNC pulse
    -- Does: nothing.
    -- Expects: line 492 after 15744028 ns, VSYNC '1' one clock period
    -- later, after 15744036 ns.
    -- Why: the last line of the VSYNC pulse (VG05, V03).
    -- Finds: VSYNC to line 490 or 492; VSYNC only in the visible pixels
    -- of its lines; the VSYNC width one off in the package.
    -- rising edge at 15744020 ns, now 15744021 ns
    wait_edges(line_time_tb_c * (vsync_last_tb_c + 1 - vsync_first_tb_c)
               - 2);
    -- rising edge at 15744028 ns, check at 15744029 ns: VSYNC '0'
    check_edges(1, 0, vsync_last_tb_c + 1, '1', '1', '0',
                "T7: first line after VSYNC");
    -- rising edge at 15744036 ns, check at 15744037 ns: VSYNC '1'
    check_edges(1, 0, vsync_last_tb_c + 1, '1', '1', '1', "T7: VSYNC high");

    -- T8: end of a frame
    -- Does: nothing.
    -- Expects: pixel 799 of line 524 at 16800020 ns. Pixel 0 of line 0
    -- after 16800028 ns, 2100000 clock periods after the pixel 0 of the
    -- first frame. 525 lines of HSYNC: 252000 clock periods. VSYNC low
    -- for 8000 clock periods, 2 lines.
    -- Why: the frame has 525 lines (VG05) and starts again.
    -- Finds: the line counter wrapping at 523 or to 1; the back porch
    -- of the frame one off in the package. A line counter wrapping at
    -- 525 stops the simulation before the check of the new frame.
    -- rising edge at 16800012 ns, now 16800013 ns
    wait_edges(line_time_tb_c * (frame_lines_tb_c - vsync_last_tb_c - 1)
               - 3);
    -- rising edge at 16800020 ns, check at 16800021 ns: line 524
    check_edges(1, line_pixels_tb_c - 1, frame_lines_tb_c - 1, '1', '1',
                '1', "T8: last pixel of the frame");
    -- rising edge at 16800028 ns, check at 16800029 ns: line 0
    check_edges(1, 0, 0, '0', '1', '1', "T8: first pixel of the frame");
    check_count(252000, 8000, "T8");

    -- T9: reset in a run
    -- Does: E = 16860060 ns, the last rising edge of pixel 700 in line 1
    -- of the second frame. At E the pixel pulse is '1', HSYNC is low,
    -- black_o is '1'. Reset on at 16860061 ns, off at 16860063 ns: 2 ns,
    -- with no edge of the clock in between.
    -- Expects: pixel 0, line 0, black_o '0', both syncs '1' at
    -- 16860062 ns, at once. Pixel 0 at the rising edges 16860068 to
    -- 16860100 ns, pixel 1 after 16860108 ns, the 6th rising edge after
    -- the reset. 252703 clock periods of HSYNC low: 525 lines, line 0
    -- and 223 clock periods of line 1.
    -- Why: the reset is asynchronous, so all flip-flops must take it
    -- without an edge of the clock. It comes while the pixel pulse is
    -- '1': the pixel must not step after it.
    -- Finds: no reset branch, a synchronous reset or rst_i not in the
    -- sensitivity list, in each of the four clocked processes; the pixel
    -- pulse not reset.
    -- rising edge at 16860060 ns (E), now 16860061 ns
    wait_edges(line_time_tb_c + pixel_div_tb_c * (reset_pixel_tb_c + 1)
               - 1);
    rst_s <= '1';
    WAIT FOR settle_c; -- 16860062 ns, no rising edge since the reset
    check_outputs(0, 0, '0', '1', '1', "T9: reset at once");
    WAIT FOR settle_c; -- 16860063 ns, 1 ns before the falling edge
    rst_s <= '0';
    -- rising edges 16860068 to 16860100 ns, checks 16860069 to
    -- 16860101 ns: pixel 0
    check_edges(pixel_div_tb_c, 0, 0, '0', '1', '1',
                "T9: after the reset");
    -- rising edge at 16860108 ns, check at 16860109 ns: pixel 1
    check_edges(1, 1, 0, '0', '1', '1', "T9: first step");
    check_count(252703, 8000, "T9");

    -- Result, still at 16860109 ns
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

END tb_vga_sync_a;