--! @file    rst_sync_a.vhd
--! @brief   Reset synchronizer, architecture
--! @author  M.Sellami
--------------------------------------------------------------------------

ARCHITECTURE rst_sync_a OF rst_sync_e IS

  SIGNAL sync_ff_1_s : std_logic; --! first flip-flop, can be metastable
  SIGNAL sync_ff_2_s : std_logic; --! second flipflop, stable

BEGIN

  --! @brief Asynchronous reset, released after two rising edges
  sync_ff_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      sync_ff_1_s <= '1';
      sync_ff_2_s <= '1';
    ELSIF (clk_i'event AND clk_i = '1') THEN
      sync_ff_1_s <= '0';
      sync_ff_2_s <= sync_ff_1_s;  --! 2nd stage: ff1 gets 1 clk to settle
    END IF;
  END PROCESS sync_ff_p;

  --------------------------------------------------------------------------
  -- Output processing
  --------------------------------------------------------------------------

  rst_o <= sync_ff_2_s;

END rst_sync_a;
