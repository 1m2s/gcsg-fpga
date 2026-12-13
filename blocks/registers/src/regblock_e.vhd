-------------------------------------------------------------------------------
-- regblock_e : top level of the register block (regctrl_e + regfile_e)
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.regpkg_p.all;

entity regblock_e is
  port (
    clk_i      : in  std_logic;
    rst_i      : in  std_logic;   -- asynchronous reset, active high
    -- UART RX side
    rx_data_i  : in  std_logic_vector(7 downto 0);
    rx_valid_i : in  std_logic;
    -- UART TX side
    tx_busy_i  : in  std_logic;
    tx_data_o  : out std_logic_vector(7 downto 0);
    tx_start_o : out std_logic;
    -- to / from the other design blocks
    ro_regs_i  : in  ro_array_t;   -- status values, readable at 0x8..0xF
    rw_regs_o  : out rw_array_t;   -- configuration registers 0x0..0x7
    err_o      : out std_logic     -- invalid command (e.g. to an LED)
  );
end entity regblock_e;
