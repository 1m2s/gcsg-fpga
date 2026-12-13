-------------------------------------------------------------------------------
-- regfile_a : architecture of regfile_e
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.regpkg_p.all;

architecture regfile_a of regfile_e is

  signal regs_s : rw_array_t;  -- the read/write registers

begin

  -- write process: store wdata_i in the addressed RW register.
  -- Writes to read-only addresses (0x8..0xF) are ignored.
  write_p : process (clk_i, rst_i)
  begin
    if rst_i = '1' then
      regs_s <= RW_RESET_C;
    elsif rising_edge(clk_i) then
      if we_i = '1' and unsigned(addr_i) < NUM_RW_C then
        regs_s(to_integer(unsigned(addr_i))) <= wdata_i;
      end if;
    end if;
  end process write_p;

  -- read multiplexer (combinational): select RW or RO register by address
  read_p : process (addr_i, regs_s, ro_regs_i)
    variable a_v : natural range 0 to 15;
  begin
    a_v := to_integer(unsigned(addr_i));
    if a_v < NUM_RW_C then
      rdata_o <= regs_s(a_v);
    else
      rdata_o <= ro_regs_i(a_v - NUM_RW_C);
    end if;
  end process read_p;

  rw_regs_o <= regs_s;

end architecture regfile_a;
