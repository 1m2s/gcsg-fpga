-------------------------------------------------------------------------------
-- regfile_e : register storage (8 x RW) and read multiplexer (RW + RO)
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.regpkg_p.all;

entity regfile_e is
  port (
    clk_i     : in  std_logic;                     -- system clock
    rst_i     : in  std_logic;                     -- asynchronous reset, active high
    we_i      : in  std_logic;                     -- write strobe (1 clock cycle)
    addr_i    : in  std_logic_vector(3 downto 0);  -- register address
    wdata_i   : in  std_logic_vector(7 downto 0);  -- data to write
    ro_regs_i : in  ro_array_t;                    -- read-only values (addr 0x8..0xF)
    rdata_o   : out std_logic_vector(7 downto 0);  -- content of addressed register
    rw_regs_o : out rw_array_t                     -- all RW registers in parallel
  );
end entity regfile_e;
