--! @file  sens_in_a.vhd
--! @brief  Architecture of the sensor input (light gate)
--! @author  M.Sellami
--------------------------------------------------------------------------

--! @brief Synchronizer, debouncer and edge detector in a row
ARCHITECTURE sens_in_a OF sens_in_e IS

  SIGNAL sync_ff_1_s : std_logic; --! first flip-flop, can be metastable
  SIGNAL sync_ff_2_s : std_logic; --! second flip-flop, stable
  SIGNAL cnt_s : integer RANGE 0 TO deb_cycles_g - 1; --! the count
  SIGNAL state_s : std_logic; --! the belief, '1' = beam blocked
  SIGNAL state_prev_s : std_logic; --! the belief one clock earlier
  SIGNAL pass_s : std_logic; --! one pulse per interruption

BEGIN

  ------------------------------------------------------------------------
  -- Stage 1: synchronizer
  ------------------------------------------------------------------------

  --! @brief Two flip-flops in a row for the asynchronous input
  sync_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      sync_ff_1_s <= '0';
      sync_ff_2_s <= '0';
    ELSIF (clk_i'event AND clk_i = '1') THEN
      sync_ff_1_s <= sens_i;
      sync_ff_2_s <= sync_ff_1_s;
    END IF;
  END PROCESS sync_p;

  ------------------------------------------------------------------------
  -- Stage 2: debouncer
  ------------------------------------------------------------------------

  --! @brief Changes the belief after deb_cycles_g equal samples in a row
  deb_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      cnt_s <= 0;
      state_s <= '0';
    ELSIF (clk_i'event AND clk_i = '1') THEN
      IF (sync_ff_2_s = state_s) THEN
        -- input agrees with the belief
        cnt_s <= 0;
      ELSIF (cnt_s = deb_cycles_g - 1) THEN
        -- input disagrees and the limit is reached
        state_s <= sync_ff_2_s;
        cnt_s <= 0;
      ELSE
        -- input disagrees, limit not yet reached
        cnt_s <= cnt_s + 1;
      END IF;
    END IF;
  END PROCESS deb_p;

  ------------------------------------------------------------------------
  -- Stage 3: edge detector
  ------------------------------------------------------------------------

  --! @brief One clock period high when the belief goes from '0' to '1'
  edge_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      state_prev_s <= '0';
      pass_s <= '0';
    ELSIF (clk_i'event AND clk_i = '1') THEN
      -- keep the belief of this tick for the next tick
      state_prev_s <= state_s;
      -- '1' when state_s is '1' and state_prev_s is still '0'
      pass_s <= state_s AND NOT state_prev_s;
    END IF;
  END PROCESS edge_p;

  ------------------------------------------------------------------------
  -- output processing
  ------------------------------------------------------------------------

  pass_o <= pass_s;

END sens_in_a;



