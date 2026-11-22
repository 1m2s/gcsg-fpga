--! @file  baud_gen_a.vhd
--! @brief  Architecture of the baud generator
--! @author  M.Sellami
--------------------------------------------------------------------------

--! @brief Down counter that gives one baud tick each time it is at 0
ARCHITECTURE baud_gen_a OF baud_gen_e IS

  --! clock periods left until the next baud tick
  --! the range comes from 9600 baud, it has the larger divider
  SIGNAL baud_div_count_s : integer RANGE 0 TO baud_div_9600_c - 1;
  SIGNAL baud_tick_s : std_logic; --! baud tick, one clock period

BEGIN

  ------------------------------------------------------------------------
  -- Divider for the baud tick
  ------------------------------------------------------------------------

  --! @brief Counts down to 0, then gives a baud tick and loads the divider
  baud_tick_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      baud_div_count_s <= 0;
      baud_tick_s <= '0';
    ELSIF (clk_i'event AND clk_i = '1') THEN
      IF (baud_div_count_s = 0) THEN
        -- the count is over, the selection is read only here
        IF (baud_select_i = '1') THEN
          baud_div_count_s <= baud_div_19200_c - 1;
        ELSE
          baud_div_count_s <= baud_div_9600_c - 1;
        END IF;
        baud_tick_s <= '1';
      ELSE
        baud_div_count_s <= baud_div_count_s - 1;
        baud_tick_s <= '0';
      END IF;
    END IF;
  END PROCESS baud_tick_p;

  ------------------------------------------------------------------------
  -- output processing
  ------------------------------------------------------------------------

  baud_tick_o <= baud_tick_s;

END baud_gen_a;