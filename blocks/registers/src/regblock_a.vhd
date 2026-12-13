-------------------------------------------------------------------------------
-- regblock_a : architecture of regblock_e
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.regpkg_p.all;

architecture regblock_a of regblock_e is

  signal we_s    : std_logic;
  signal addr_s  : std_logic_vector(3 downto 0);
  signal wdata_s : std_logic_vector(7 downto 0);
  signal rdata_s : std_logic_vector(7 downto 0);

begin

  ctrl_i0 : entity work.regctrl_e(regctrl_a)
    port map (
      clk_i      => clk_i,
      rst_i      => rst_i,
      rx_data_i  => rx_data_i,
      rx_valid_i => rx_valid_i,
      tx_busy_i  => tx_busy_i,
      rdata_i    => rdata_s,
      we_o       => we_s,
      addr_o     => addr_s,
      wdata_o    => wdata_s,
      tx_data_o  => tx_data_o,
      tx_start_o => tx_start_o,
      err_o      => err_o
    );

  file_i0 : entity work.regfile_e(regfile_a)
    port map (
      clk_i     => clk_i,
      rst_i     => rst_i,
      we_i      => we_s,
      addr_i    => addr_s,
      wdata_i   => wdata_s,
      ro_regs_i => ro_regs_i,
      rdata_o   => rdata_s,
      rw_regs_o => rw_regs_o
    );

end architecture regblock_a;
