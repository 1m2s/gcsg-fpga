--! @file  tb_vga_image.vhd
--! @brief  Self-checking testbench of the VGA image block
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;
  USE ieee.numeric_std.ALL;
  USE ieee.math_real.ALL;
LIBRARY work;
  USE work.gcsg_pkg.ALL;

--! @brief Testbench has no ports
ENTITY tb_vga_image_e IS
END tb_vga_image_e;

--! @brief Clock, stimulus, change counter and checks for vga_image_e
ARCHITECTURE tb_vga_image_a OF tb_vga_image_e IS

  CONSTANT clk_period_c : time := 8 ns; --! 125 MHz
  CONSTANT settle_c : time := 1 ns; --! wait before a check
  CONSTANT sine_samples_tb_c : positive := 32; --! samples in one period
  CONSTANT sine_middle_tb_c : real := 128.0; --! middle of the sine
  CONSTANT sine_peak_tb_c : real := 127.0; --! peak of the sine
  CONSTANT axis_line_tb_c : positive := 240; --! line of the axis
  CONSTANT curve_green_tb_c : natural := 63; --! green of the curve
  CONSTANT axis_red_tb_c : natural := 8; --! red of the axis
  CONSTANT axis_green_tb_c : natural := 16; --! green of the axis
  CONSTANT axis_blue_tb_c : natural := 8; --! blue of the axis
  CONSTANT margin_c : positive := 3; --! extra rising edges after an event

  --! @brief Expected line of the curve for the table place place_i, from
  --! a numerical sine: value = round(128 + 127 * sin(2 * pi * place_i /
  --! 32)). Full amplitude (half_i = '0'): 240 + 128 - value. Half
  --! amplitude (half_i = '1'): 240 + 64 - value / 2, rounded down
  FUNCTION expected_line_f (place_i : IN natural; half_i : IN std_logic)
    RETURN natural IS
    VARIABLE value_v : natural; --! the sine value as a number
  BEGIN
    value_v := natural(round(sine_middle_tb_c + sine_peak_tb_c
      * sin(math_2_pi * real(place_i) / real(sine_samples_tb_c))));
    IF (half_i = '1') THEN
      RETURN axis_line_tb_c + natural(sine_middle_tb_c) / 2 - value_v / 2;
    ELSE
      RETURN axis_line_tb_c + natural(sine_middle_tb_c) - value_v;
    END IF;
  END FUNCTION expected_line_f;

  SIGNAL clk_s : std_logic := '0'; --! clock
  SIGNAL rst_s : std_logic := '1'; --! reset
  --
  --! wire for line_count_i, it starts on the axis
  SIGNAL line_number_s : vga_line_count_t := axis_line_tb_c;
  SIGNAL pixel_number_s : vga_pixel_count_t := 0; --! wire for pixel_count_i
  SIGNAL blank_s : std_logic := '0'; --! wire for black_i
  SIGNAL frequency_bit_s : std_logic := '0'; --! wire for frequency_select_i
  SIGNAL amplitude_bit_s : std_logic := '0'; --! wire for amplitude_select_i
  SIGNAL red_value_s : vga_red_t; --! wire for red_o
  SIGNAL green_value_s : vga_green_t; --! wire for green_o
  SIGNAL blue_value_s : vga_blue_t; --! wire for blue_o
  --
  --! the colour as it was read at the rising edge before, it starts with
  --! the reset value, black
  SIGNAL red_prev_s : vga_red_t := (OTHERS => '0');
  SIGNAL green_prev_s : vga_green_t := (OTHERS => '0');
  SIGNAL blue_prev_s : vga_blue_t := (OTHERS => '0');
  SIGNAL change_count_s : natural := 0; --! colour changes since 0 ns
  SIGNAL sim_end_s : std_logic := '0'; --! stops the clock

BEGIN

  -- The wires are not named like signals inside the dut: red_s,
  -- green_s, blue_s, curve_s, pixel_now_s and pixel_next_s are names in
  -- vga_image.

  --! @brief Puts the DUT into the tb, it has no generics
  dut : vga_image_e
    PORT MAP(
      clk_i => clk_s,
      rst_i => rst_s,
      line_count_i => line_number_s,
      pixel_count_i => pixel_number_s,
      black_i => blank_s,
      frequency_select_i => frequency_bit_s,
      amplitude_select_i => amplitude_bit_s,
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

  --! @brief Counts the rising edges at which the colour is read with
  --! another value than at the rising edge before
  count_p : PROCESS(clk_s)
  BEGIN
    IF (clk_s'event AND clk_s = '1') THEN
      IF (red_value_s /= red_prev_s OR green_value_s /= green_prev_s OR
          blue_value_s /= blue_prev_s) THEN
        change_count_s <= change_count_s + 1;
      END IF;
      red_prev_s <= red_value_s;
      green_prev_s <= green_value_s;
      blue_prev_s <= blue_value_s;
    END IF;
  END PROCESS count_p;

  --! @brief Puts pixels, bits and the reset on the inputs and checks the
  --! colours
  stim_p : PROCESS

    VARIABLE pass_v : integer := 0; --! passed checks
    VARIABLE fail_v : integer := 0; --! failed checks
    VARIABLE line_v : natural; --! expected line of the curve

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

    --! @brief Does these three checks after each of n_i rising edges
    PROCEDURE check_edges (n_i : IN positive; red_i : IN natural;
      green_i : IN natural; blue_i : IN natural; msg_i : IN string) IS
    BEGIN
      FOR i IN 1 TO n_i LOOP
        WAIT UNTIL clk_s = '1';
        WAIT FOR settle_c;
        check_colour(red_i, green_i, blue_i, msg_i);
      END LOOP;
    END PROCEDURE check_edges;

    --! @brief Plays vga_sync: puts pixel_i and line_i on the two counts,
    --! 2 ns after the call (3 ns after an edge). Checks the colours after
    --! the next rising edge. Three checks.
    PROCEDURE check_pixel (pixel_i : IN vga_pixel_count_t;
      line_i : IN vga_line_count_t; red_i : IN natural;
      green_i : IN natural; blue_i : IN natural; msg_i : IN string) IS
    BEGIN
      WAIT FOR clk_period_c / 4;
      pixel_number_s <= pixel_i;
      line_number_s <= line_i;
      check_edges(1, red_i, green_i, blue_i, msg_i);
    END PROCEDURE check_pixel;

    --! @brief Checks the number of colour changes since 0 ns
    PROCEDURE check_count (count_i : IN natural; msg_i : IN string) IS
    BEGIN
      check(change_count_s = count_i, msg_i & ": changes");
    END PROCEDURE check_count;

    --! @brief Plays reg_file: changes frequency_select_i and
    --! amplitude_select_i together, 2 ns after the call (3 ns after an
    --! edge)
    PROCEDURE set_select (frequency_i : IN std_logic;
      amplitude_i : IN std_logic) IS
    BEGIN
      WAIT FOR clk_period_c / 4;
      frequency_bit_s <= frequency_i;
      amplitude_bit_s <= amplitude_i;
    END PROCEDURE set_select;

    --! @brief Plays vga_sync: changes black_i 2 ns after the call (3 ns
    --! after an edge)
    PROCEDURE set_black (black_i : IN std_logic) IS
    BEGIN
      WAIT FOR clk_period_c / 4;
      blank_s <= black_i;
    END PROCEDURE set_black;

  BEGIN

    -- Times are for clk_period_c = 8 ns and margin_c = 3.
    -- Rising edges: 4, 12, 20, ... ns. A check is 1 ns after its edge.
    -- The testbench plays vga_sync and reg_file: it puts any pixel, line
    -- and bit on the inputs. An input changes 3 ns after a rising edge.
    -- The colours come from flip-flops: they show the inputs after the
    -- next rising edge, 5 ns later. check_pixel does one pixel in one
    -- clock period.
    -- The expected lines of the curve come from expected_line_f, a
    -- numerical sine, not from the package.
    -- A table place is 8 pixels wide at 1 kHz and 4 pixels wide at
    -- 2 kHz: the place of pixel p is p / 8 or p / 4, rounded down, and
    -- after place 31 comes place 0 again. A pixel is green when its line
    -- lies between the curve line of its place and the curve line of the
    -- place of the pixel after it, limits included. So the last pixel of
    -- a place joins the two steps, the others are flat.
    -- Colours: curve R 0, G 63, B 0; axis R 8, G 16, B 8; else 0.
    -- count_p compares the colour at every rising edge with the rising
    -- edge before and counts the changes. A change after the rising edge
    -- x is counted at x + 8 ns. The count runs from 0 ns, a reset does
    -- not clear it.
    -- Time comments: first the rising edge, then the action.

    -- T1: reset
    -- Does: reset is on from 0 ns to 23 ns. The inputs show pixel 0 on
    -- line 240, place 0 at full amplitude: a green pixel.
    -- Expects: all colours 0 at the rising edges 4, 12 and 20 ns. Green
    -- after 28 ns, the first rising edge after the reset.
    -- Why: every later test starts from this known state. The pixel on
    -- the inputs is green, so a reset that does not act is seen.
    -- Finds: a wrong middle value, or the two middle values swapped; <
    -- and > in place of <= and >= in curve_p; the axis over the curve; a
    -- wrong colour of the curve; no reset branch, a wrong reset value or
    -- a reset on the wrong level in colour_p; an output not driven; the
    -- axis one line off in the package.
    -- rising edges 4 to 20 ns, checks 5 to 21 ns
    check_edges(3, 0, 0, 0, "T1: during the reset");
    WAIT FOR clk_period_c / 4; -- rising edge at 20 ns, now 23 ns
    rst_s <= '0';
    -- rising edge at 28 ns, check at 29 ns
    check_edges(1, 0, curve_green_tb_c, 0, "T1: after the reset");

    -- T2: the step up from place 4 to place 5, 1 kHz, full amplitude
    -- Does: pixel 38 on line 134. Pixel 39, the last pixel of place 4
    -- (pixels 32 to 39), on the lines 134, 133, 151, 150. Pixel 40, the
    -- first pixel of place 5, on line 150.
    -- Expects: pixel 38 is flat on line 150: line 134 black. Pixel 39
    -- joins line 150 of place 4 and line 134 of place 5: the lines 134
    -- to 150 green, 133 and 151 black. Pixel 40 is flat on line 134:
    -- line 150 black.
    -- Why: the basic job of the block (VG01) and the joining of two
    -- steps (VD11 to VD13), the limits included (V03). The curve goes up
    -- the screen, so the curve line of the next pixel is the smaller
    -- one. From pixel 38 to 39 only the next place changes, from 39 to
    -- 40 only the place now.
    -- Finds: no joining; the next pixel taken as the pixel before or two
    -- pixels on; 1 kHz and 2 kHz swapped, or always 2 kHz; the 1 kHz
    -- place one bit off; the amplitude bit inverted; the curve upside
    -- down; only the first direction, > in place of >= in the second
    -- one, or AND in place of OR in curve_p; the ELSE of curve_p taken
    -- out; a signal missing in the sensitivity list of table_place_p,
    -- curve_line_p or curve_p; grey in place of black; a wrong table
    -- value at place 4.
    line_v := expected_line_f(5, '0'); -- line 134
    -- rising edges 36 to 76 ns, checks 37 to 77 ns
    check_pixel(38, line_v, 0, 0, 0, "T2: pixel 38: flat");
    check_pixel(39, line_v, 0, curve_green_tb_c, 0, "T2: upper limit");
    check_pixel(39, line_v - 1, 0, 0, 0, "T2: above the step");
    line_v := expected_line_f(4, '0'); -- line 150
    check_pixel(39, line_v + 1, 0, 0, 0, "T2: below the step");
    check_pixel(39, line_v, 0, curve_green_tb_c, 0, "T2: lower limit");
    check_pixel(40, line_v, 0, 0, 0, "T2: pixel 40: flat");
    check_count(5, "T2");

    -- T3: the step down from place 12 to place 13
    -- Does: pixel 103, the last pixel of place 12, on the lines 149,
    -- 150, 169, 170.
    -- Expects: the lines 150 to 169 green, 149 and 170 black.
    -- Why: the other direction: the curve goes down the screen, so the
    -- curve line of the next pixel is the larger one.
    -- Finds: only the second direction in curve_p; < in place of <= in
    -- the first direction.
    line_v := expected_line_f(12, '0'); -- line 150
    -- rising edges 84 to 108 ns, checks 85 to 109 ns
    check_pixel(103, line_v - 1, 0, 0, 0, "T3: above the step");
    check_pixel(103, line_v, 0, curve_green_tb_c, 0, "T3: upper limit");
    line_v := expected_line_f(13, '0'); -- line 169
    check_pixel(103, line_v, 0, curve_green_tb_c, 0, "T3: lower limit");
    check_pixel(103, line_v + 1, 0, 0, 0, "T3: below the step");
    check_count(7, "T3");

    -- T4: top and bottom of the curve
    -- Does: pixel 67 in place 8 on line 113, pixel 195 in place 24 on
    -- line 367.
    -- Expects: both green.
    -- Why: the highest and the lowest line of the curve (V03).
    -- Finds: a wrong top or bottom value of the table; a table place of
    -- 4 bits in the package.
    -- rising edges 116 to 124 ns, checks 117 to 125 ns
    check_pixel(67, expected_line_f(8, '0'), 0, curve_green_tb_c, 0,
                "T4: top");
    check_pixel(195, expected_line_f(24, '0'), 0, curve_green_tb_c, 0,
                "T4: bottom");
    check_count(9, "T4");

    -- T5: the axis
    -- Does: pixel 3, in place 0, on line 240. Then pixel 67, the top of
    -- the curve, on the lines 239, 241, 240.
    -- Expects: pixel 3 is on the curve and on the axis: green. Pixel 67:
    -- the lines 239 and 241 black, line 240 grey.
    -- Why: the axis is line 240, the middle of the screen. The curve
    -- lies over the axis.
    -- Finds: the axis on line 239 or 241; a wrong colour of the axis,
    -- also in the package.
    -- rising edges 132 to 156 ns, checks 133 to 157 ns
    check_pixel(3, axis_line_tb_c, 0, curve_green_tb_c, 0,
                "T5: curve over the axis");
    check_pixel(67, axis_line_tb_c - 1, 0, 0, 0, "T5: line above");
    check_pixel(67, axis_line_tb_c + 1, 0, 0, 0, "T5: line below");
    check_pixel(67, axis_line_tb_c, axis_red_tb_c, axis_green_tb_c,
                axis_blue_tb_c, "T5: axis");
    check_count(10, "T5");

    -- T6: black
    -- Does: black_i '1' on the axis pixel of T5. Then pixel 3 on line
    -- 240, a curve pixel, black_i still '1'.
    -- Expects: all colours 0 after the next rising edge, on the axis and
    -- on the curve.
    -- Why: the colours are 0 outside the visible area (VG03), whatever
    -- the pixel shows.
    -- Finds: black_i not used; the axis or the curve over black.
    set_black('1'); -- rising edge at 156 ns, change at 159 ns
    -- rising edge at 164 ns, check at 165 ns
    check_edges(1, 0, 0, 0, "T6: black on the axis");
    -- rising edge at 172 ns, check at 173 ns
    check_pixel(3, axis_line_tb_c, 0, 0, 0, "T6: black on the curve");
    check_count(12, "T6");

    -- T7: black_i changes between two rising edges
    -- Does: black_i '0' 3 ns after a rising edge, the curve pixel of T6
    -- stays.
    -- Expects: still 0 1 ns after the change, green after the next
    -- rising edge.
    -- Why: the colours come from flip-flops (VD7): no glitch at the pins,
    -- the same delay of one clock period as HSYNC and VSYNC.
    -- Finds: the colours without their flip-flops.
    WAIT FOR clk_period_c / 4; -- rising edge at 172 ns, now 175 ns
    blank_s <= '0';
    WAIT FOR settle_c; -- 176 ns, no rising edge since the change
    check_colour(0, 0, 0, "T7: not at once");
    -- rising edge at 180 ns, check at 181 ns
    check_edges(1, 0, curve_green_tb_c, 0, "T7: next rising edge");
    check_count(12, "T7");

    -- T8: frequency bit to 2 kHz
    -- Does: pixel 17 on line 150 at 1 kHz. Then only the frequency bit
    -- changes to '1'. Then pixel 127, the last pixel of place 31 at
    -- 2 kHz (pixels 124 to 127), on the lines 239, 240, 265, 266.
    -- Expects: pixel 17 is in place 2 at 1 kHz: black. At 2 kHz it is
    -- in place 4 (pixels 16 to 19): green, after the next rising edge.
    -- Pixel 127 joins line 265 of place 31 and line 240 of place 0 of
    -- the next period: the lines 240 to 265 green, 239 and 266 black.
    -- Why: the frequency bit changes the picture (SG02) from the next
    -- clock period on. Only the bit changes, the pixel stays. After
    -- place 31 comes place 0 (V03).
    -- Finds: the frequency bit ignored, or missing in the sensitivity
    -- list of table_place_p; the frequency bit used as the amplitude
    -- bit; the 2 kHz place one bit off; no joining at 2 kHz. A table
    -- place of 6 bits in the package stops the simulation here.
    line_v := expected_line_f(4, '0'); -- line 150
    -- rising edge at 188 ns, check at 189 ns
    check_pixel(17, line_v, 0, 0, 0, "T8: 1 kHz");
    set_select('1', '0'); -- rising edge at 188 ns, change at 191 ns
    -- rising edge at 196 ns, check at 197 ns
    check_edges(1, 0, curve_green_tb_c, 0, "T8: 2 kHz");
    line_v := expected_line_f(31, '0'); -- line 265
    -- rising edges 204 to 228 ns, checks 205 to 229 ns
    check_pixel(127, axis_line_tb_c - 1, 0, 0, 0, "T8: above the step");
    check_pixel(127, axis_line_tb_c, 0, curve_green_tb_c, 0,
                "T8: upper limit");
    check_pixel(127, line_v, 0, curve_green_tb_c, 0, "T8: lower limit");
    check_pixel(127, line_v + 1, 0, 0, 0, "T8: below the step");
    check_count(17, "T8");

    -- T9: amplitude bit to half
    -- Does: pixel 17 on line 150 at 2 kHz. Then only the amplitude bit
    -- changes to '1'. Then pixel 17 on line 195, pixel 33 (place 8) on
    -- line 177 and pixel 97 (place 24) on line 304.
    -- Expects: line 150 green, black after the amplitude bit. Line 195,
    -- the half line of place 4, green. The top line 177 and the bottom
    -- line 304 of the half curve green.
    -- Why: the amplitude bit changes the picture (SG03): half the
    -- height, the same axis. Only the bit changes, the pixel stays.
    -- Finds: the half without the shift, or with a shift by two; the
    -- amplitude bit ignored, or missing in the sensitivity list of
    -- curve_line_p; a wrong middle value of half.
    line_v := expected_line_f(4, '0'); -- line 150
    -- rising edge at 236 ns, check at 237 ns
    check_pixel(17, line_v, 0, curve_green_tb_c, 0, "T9: full");
    set_select('1', '1'); -- rising edge at 236 ns, change at 239 ns
    -- rising edge at 244 ns, check at 245 ns
    check_edges(1, 0, 0, 0, "T9: half");
    -- rising edges 252 to 268 ns, checks 253 to 269 ns
    check_pixel(17, expected_line_f(4, '1'), 0, curve_green_tb_c, 0,
                "T9: half line");
    check_pixel(33, expected_line_f(8, '1'), 0, curve_green_tb_c, 0,
                "T9: top");
    check_pixel(97, expected_line_f(24, '1'), 0, curve_green_tb_c, 0,
                "T9: bottom");
    check_count(21, "T9");

    -- T10: reset in a run
    -- Does: pixel 3 on line 240: green at half amplitude too. Reset on
    -- at 277 ns, off at 279 ns: 2 ns, with no edge of the clock in
    -- between.
    -- Expects: all colours 0 at 278 ns, at once. Green again at the
    -- 1 + margin_c rising edges 284 to 308 ns.
    -- Why: the reset is asynchronous, so the colours must take it
    -- without an edge of the clock.
    -- Finds: rst_i not in the sensitivity list of colour_p; a
    -- synchronous reset (the count finds it first, in T2).
    -- rising edge at 276 ns, check at 277 ns
    check_pixel(3, axis_line_tb_c, 0, curve_green_tb_c, 0,
                "T10: before the reset");
    rst_s <= '1';
    WAIT FOR settle_c; -- 278 ns, no rising edge since the reset
    check_colour(0, 0, 0, "T10: reset at once");
    WAIT FOR settle_c; -- 279 ns, 1 ns before the falling edge
    rst_s <= '0';
    -- rising edges 284 to 308 ns, checks 285 to 309 ns
    check_edges(1 + margin_c, 0, curve_green_tb_c, 0,
                "T10: after the reset");
    check_count(23, "T10");

    -- Result, still at 309 ns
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

END tb_vga_image_a;