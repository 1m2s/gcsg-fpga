--! @file  per_hold_a.vhd
--! @brief  Architecture of the period hold block
--! @author  M.Sellami
--------------------------------------------------------------------------

--! @brief One register for the period, one flip-flop for the valid bit
ARCHITECTURE per_hold_a OF per_hold_e IS

  SIGNAL period_hold_s : period_t; --! last whole period
  SIGNAL period_valid_s : std_logic; --! '1': a period was stored

BEGIN

  ------------------------------------------------------------------------
  -- Period register
  ------------------------------------------------------------------------

  --! @brief Stores the count of the DataPath at its latch pulse
  hold_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      period_hold_s <= (OTHERS => '0');
      period_valid_s <= '0';
    ELSIF (clk_i'event AND clk_i = '1') THEN
      IF (latch_i = '1') THEN
        -- the DataPath clears its count one clock period after the pulse
        period_hold_s <= period_i;
        period_valid_s <= '1';
      END IF;
    END IF;
  END PROCESS hold_p;

  ------------------------------------------------------------------------
  -- Output processing
  ------------------------------------------------------------------------

  --! @brief Puts the valid bit on its place in STATUS, all other bits '0'
  status_p : PROCESS(period_valid_s)
  BEGIN
    status_o <= (OTHERS => '0');
    status_o(status_valid_bit_c) <= period_valid_s;
  END PROCESS status_p;

  period_o <= period_hold_s;

END per_hold_a;
