--! @file  sine_gen_a.vhd
--! @brief  Architecture of the sine generator
--! @author  M.Sellami
--------------------------------------------------------------------------

--! @brief Down counter for the sample tick, sample counter and sine table
ARCHITECTURE sine_gen_a OF sine_gen_e IS

  --! clock periods left until the next sample tick
  --! the range comes from 1 kHz, it has the larger divider
  SIGNAL sample_div_count_s : integer RANGE 0 TO sample_div_1khz_c - 1;
  SIGNAL sample_tick_s : std_logic; --! sample tick, one clock period
  --
  --! samples of this period before the sample now, the place in the table
  SIGNAL sample_count_s : integer RANGE 0 TO sine_samples_c - 1;
  SIGNAL sine_full_s : sine_value_t; --! table value, full amplitude
  SIGNAL sine_value_s : sine_value_t; --! value after the amplitude bit

BEGIN

  ------------------------------------------------------------------------
  -- Divider for the sample tick
  ------------------------------------------------------------------------

  --! @brief Counts down to 0, then gives a sample tick and loads the divider
  sample_tick_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      -- the frequency bit of reg_file is '0' after a reset: 1 kHz
      sample_div_count_s <= sample_div_1khz_c - 1;
      sample_tick_s <= '0';
    ELSIF (clk_i'event AND clk_i = '1') THEN
      IF (sample_div_count_s = 0) THEN
        -- the sample time is over, the frequency bit is read only here
        IF (frequency_select_i = '1') THEN
          sample_div_count_s <= sample_div_2khz_c - 1;
        ELSE
          sample_div_count_s <= sample_div_1khz_c - 1;
        END IF;
        sample_tick_s <= '1';
      ELSE
        sample_div_count_s <= sample_div_count_s - 1;
        sample_tick_s <= '0';
      END IF;
    END IF;
  END PROCESS sample_tick_p;

  ------------------------------------------------------------------------
  -- Sample counter
  ------------------------------------------------------------------------

  --! @brief Goes to the next sample at every sample tick, after 31 comes 0
  sample_count_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      -- the sine starts in the middle and rises
      sample_count_s <= 0;
    ELSIF (clk_i'event AND clk_i = '1') THEN
      IF (sample_tick_s = '1') THEN
        IF (sample_count_s = sine_samples_c - 1) THEN
          -- the period is over, the next one starts
          sample_count_s <= 0;
        ELSE
          sample_count_s <= sample_count_s + 1;
        END IF;
      END IF;
    END IF;
  END PROCESS sample_count_p;

  ------------------------------------------------------------------------
  -- Sine table and amplitude
  ------------------------------------------------------------------------

  -- the table is a constant of the package, it needs no flip-flops
  sine_full_s <= sine_table_c(sample_count_s);

  --! @brief Full: the table value. Half: the table value shifted right
  amplitude_p : PROCESS(amplitude_select_i, sine_full_s)
  BEGIN
    IF (amplitude_select_i = '1') THEN
      -- one bit to the right halves the value: 0 to 127, the middle 64
      sine_value_s <= '0' & sine_full_s(sine_width_c - 1 DOWNTO 1);
    ELSE
      sine_value_s <= sine_full_s;
    END IF;
  END PROCESS amplitude_p;

  ------------------------------------------------------------------------
  -- output processing
  ------------------------------------------------------------------------

  sine_value_o <= sine_value_s;

END sine_gen_a;