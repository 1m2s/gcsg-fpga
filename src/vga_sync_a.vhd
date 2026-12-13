--! @file  vga_sync_a.vhd
--! @brief  Architecture of the VGA timing block
--! @author  M.Sellami
--------------------------------------------------------------------------

--! @brief Pixel pulse, pixel counter, line counter and the two sync pulses
ARCHITECTURE vga_sync_a OF vga_sync_e IS

  --! clock periods left until the next pixel pulse
  SIGNAL pixel_div_count_s : integer RANGE 0 TO vga_pixel_div_c - 1;
  SIGNAL pixel_pulse_s : std_logic; --! pixel pulse, one clock period
  SIGNAL pixel_count_s : vga_pixel_count_t; --! pixel now in the line
  SIGNAL line_count_s : vga_line_count_t; --! line now in the frame
  SIGNAL black_s : std_logic; --! '1': outside the visible area
  SIGNAL hsync_n_s : std_logic; --! horizontal sync, low active
  SIGNAL vsync_n_s : std_logic; --! vertical sync, low active

BEGIN

  ------------------------------------------------------------------------
  -- Divider for the pixel pulse
  ------------------------------------------------------------------------

  --! @brief Counts down to 0, then gives a pixel pulse and loads the divider
  pixel_pulse_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      -- the first pixel after a reset lasts a whole pixel time
      pixel_div_count_s <= vga_pixel_div_c - 1;
      pixel_pulse_s <= '0';
    ELSIF (clk_i'event AND clk_i = '1') THEN
      IF (pixel_div_count_s = 0) THEN
        pixel_div_count_s <= vga_pixel_div_c - 1;
        pixel_pulse_s <= '1';
      ELSE
        pixel_div_count_s <= pixel_div_count_s - 1;
        pixel_pulse_s <= '0';
      END IF;
    END IF;
  END PROCESS pixel_pulse_p;

  ------------------------------------------------------------------------
  -- Pixel counter and line counter
  ------------------------------------------------------------------------

  --! @brief Goes to the next pixel at every pixel pulse, after 799 comes 0
  pixel_count_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      pixel_count_s <= 0;
    ELSIF (clk_i'event AND clk_i = '1') THEN
      IF (pixel_pulse_s = '1') THEN
        IF (pixel_count_s = vga_line_total_c - 1) THEN
          -- the line is over, the next one starts
          pixel_count_s <= 0;
        ELSE
          pixel_count_s <= pixel_count_s + 1;
        END IF;
      END IF;
    END IF;
  END PROCESS pixel_count_p;

  --! @brief Goes to the next line at the end of a line, after 524 comes 0
  line_count_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      line_count_s <= 0;
    ELSIF (clk_i'event AND clk_i = '1') THEN
      IF (pixel_pulse_s = '1' AND pixel_count_s = vga_line_total_c - 1) THEN
        IF (line_count_s = vga_frame_total_c - 1) THEN
          -- the frame is over, the next one starts
          line_count_s <= 0;
        ELSE
          line_count_s <= line_count_s + 1;
        END IF;
      END IF;
    END IF;
  END PROCESS line_count_p;

  ------------------------------------------------------------------------
  -- Visible area
  ------------------------------------------------------------------------

  --! @brief Black outside the pixels 0 to 639 and the lines 0 to 479
  black_p : PROCESS(pixel_count_s, line_count_s)
  BEGIN
    IF (pixel_count_s >= vga_line_visible_c OR
        line_count_s >= vga_frame_visible_c) THEN
      black_s <= '1';
    ELSE
      black_s <= '0';
    END IF;
  END PROCESS black_p;

  ------------------------------------------------------------------------
  -- Sync pulses
  ------------------------------------------------------------------------

  --! @brief HSYNC low in the pixels 656 to 751, VSYNC low in the lines 490
  --! and 491. From flip-flops, because they go to the pins
  sync_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      hsync_n_s <= '1';
      vsync_n_s <= '1';
    ELSIF (clk_i'event AND clk_i = '1') THEN
      IF (pixel_count_s >= vga_line_sync_first_c AND
          pixel_count_s <= vga_line_sync_last_c) THEN
        hsync_n_s <= '0';
      ELSE
        hsync_n_s <= '1';
      END IF;
      IF (line_count_s >= vga_frame_sync_first_c AND
          line_count_s <= vga_frame_sync_last_c) THEN
        vsync_n_s <= '0';
      ELSE
        vsync_n_s <= '1';
      END IF;
    END IF;
  END PROCESS sync_p;

  ------------------------------------------------------------------------
  -- output processing
  ------------------------------------------------------------------------

  hsync_n_o <= hsync_n_s;
  vsync_n_o <= vsync_n_s;
  black_o <= black_s;
  line_count_o <= line_count_s;
  pixel_count_o <= pixel_count_s;

END vga_sync_a;