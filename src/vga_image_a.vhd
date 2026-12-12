--! @file  vga_image_a.vhd
--! @brief  Architecture of the VGA image block
--! @author  M.Sellami
--------------------------------------------------------------------------

--! @brief Draws the sine table from left to right as a curve with an axis
ARCHITECTURE vga_image_a OF vga_image_e IS

  --! pixel now in the line as a vector, some of its bits are the table place
  SIGNAL pixel_now_s : unsigned(vga_count_width_c - 1 DOWNTO 0);
  --! the pixel after the pixel now
  SIGNAL pixel_next_s : unsigned(vga_count_width_c - 1 DOWNTO 0);
  --! place in the sine table of the pixel now
  SIGNAL table_place_now_s : integer RANGE 0 TO sine_samples_c - 1;
  --! place in the sine table of the pixel after it
  SIGNAL table_place_next_s : integer RANGE 0 TO sine_samples_c - 1;
  SIGNAL sine_now_s : sine_value_t; --! table value of the pixel now
  SIGNAL sine_next_s : sine_value_t; --! table value of the pixel after it
  SIGNAL curve_line_now_s : vga_line_count_t; --! line of the curve, pixel now
  SIGNAL curve_line_next_s : vga_line_count_t; --! the same, pixel after it
  SIGNAL curve_s : std_logic; --! '1': the pixel now belongs to the curve
  SIGNAL red_s : vga_red_t; --! red value of the pixel
  SIGNAL green_s : vga_green_t; --! green value of the pixel
  SIGNAL blue_s : vga_blue_t; --! blue value of the pixel

BEGIN

  ------------------------------------------------------------------------
  -- Place in the sine table
  ------------------------------------------------------------------------

  pixel_now_s <= to_unsigned(pixel_count_i, vga_count_width_c);
  pixel_next_s <= pixel_now_s + 1;

  --! @brief Takes the table place out of the pixel count: 8 pixels have
  --! the same place at 1 kHz, 4 pixels at 2 kHz, after place 31 comes 0
  table_place_p : PROCESS(frequency_select_i, pixel_now_s, pixel_next_s)
  BEGIN
    IF (frequency_select_i = '1') THEN
      table_place_now_s <= to_integer(pixel_now_s(
        vga_step_shift_2khz_c + sine_index_width_c - 1
        DOWNTO vga_step_shift_2khz_c
      ));
      table_place_next_s <= to_integer(pixel_next_s(
        vga_step_shift_2khz_c + sine_index_width_c - 1
        DOWNTO vga_step_shift_2khz_c
      ));
    ELSE
      table_place_now_s <= to_integer(pixel_now_s(
        vga_step_shift_1khz_c + sine_index_width_c - 1
        DOWNTO vga_step_shift_1khz_c
      ));
      table_place_next_s <= to_integer(pixel_next_s(
        vga_step_shift_1khz_c + sine_index_width_c - 1
        DOWNTO vga_step_shift_1khz_c
      ));
    END IF;
  END PROCESS table_place_p;

  -- the table is a constant of the package, it needs no flip-flops
  sine_now_s <= sine_table_c(table_place_now_s);
  sine_next_s <= sine_table_c(table_place_next_s);

  ------------------------------------------------------------------------
  -- Line of the curve
  ------------------------------------------------------------------------

  --! @brief A larger sine value is a line higher on the screen, the middle
  --! value is on the axis. Half: the value without its lowest bit
  curve_line_p : PROCESS(amplitude_select_i, sine_now_s, sine_next_s)
  BEGIN
    IF (amplitude_select_i = '1') THEN
      curve_line_now_s <= vga_axis_line_c + sine_middle_half_c -
        to_integer(unsigned(sine_now_s(sine_width_c - 1 DOWNTO 1)));
      curve_line_next_s <= vga_axis_line_c + sine_middle_half_c -
        to_integer(unsigned(sine_next_s(sine_width_c - 1 DOWNTO 1)));
    ELSE
      curve_line_now_s <= vga_axis_line_c + sine_middle_full_c -
        to_integer(unsigned(sine_now_s));
      curve_line_next_s <= vga_axis_line_c + sine_middle_full_c -
        to_integer(unsigned(sine_next_s));
    END IF;
  END PROCESS curve_line_p;

  --! @brief The pixel belongs to the curve when the line now lies between
  --! the curve line of this pixel and the curve line of the pixel after
  --! it. So the steps of the curve are joined
  curve_p : PROCESS(line_count_i, curve_line_now_s, curve_line_next_s)
  BEGIN
    IF ((line_count_i >= curve_line_now_s AND
         line_count_i <= curve_line_next_s) OR
        (line_count_i >= curve_line_next_s AND
         line_count_i <= curve_line_now_s)) THEN
      curve_s <= '1';
    ELSE
      curve_s <= '0';
    END IF;
  END PROCESS curve_p;

  ------------------------------------------------------------------------
  -- Colour of the pixel
  ------------------------------------------------------------------------

  --! @brief Black outside the visible area, green on the curve, grey on
  --! the axis. From flip-flops, because the colours go to the pins
  colour_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      red_s <= (OTHERS => '0');
      green_s <= (OTHERS => '0');
      blue_s <= (OTHERS => '0');
    ELSIF (clk_i'event AND clk_i = '1') THEN
      IF (black_i = '1') THEN
        red_s <= (OTHERS => '0');
        green_s <= (OTHERS => '0');
        blue_s <= (OTHERS => '0');
      ELSIF (curve_s = '1') THEN
        red_s <= (OTHERS => '0');
        green_s <= (OTHERS => '1');
        blue_s <= (OTHERS => '0');
      ELSIF (line_count_i = vga_axis_line_c) THEN
        red_s <= vga_axis_red_c;
        green_s <= vga_axis_green_c;
        blue_s <= vga_axis_blue_c;
      ELSE
        red_s <= (OTHERS => '0');
        green_s <= (OTHERS => '0');
        blue_s <= (OTHERS => '0');
      END IF;
    END IF;
  END PROCESS colour_p;

  ------------------------------------------------------------------------
  -- output processing
  ------------------------------------------------------------------------

  red_o <= red_s;
  green_o <= green_s;
  blue_o <= blue_s;

END vga_image_a;