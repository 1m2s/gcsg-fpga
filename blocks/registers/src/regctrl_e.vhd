-------------------------------------------------------------------------------
-- regctrl_e : command FSM between UART and register file
--
-- Protocol (ASCII, typed in a terminal program):
--   Write : W <a> <h> <l>   e.g. "W3A5" writes 0xA5 into register 0x3
--   Read  : R <a>           e.g. "R3"   answers "A5" CR LF
--   <a>, <h>, <l> are hex characters 0-9, A-F (lower case also accepted).
--   'w' and 'r' are accepted too. CR, LF and space are ignored in IDLE.
--   Any other character, or a write to a read-only address (0x8..0xF),
--   aborts the command and gives a 1-cycle pulse on err_o.
--
-- UART TX handshake: tx_start_o is a 1-cycle pulse, only given while
-- tx_busy_i = '0'. The UART TX must set tx_busy_i = '1' in the clock
-- cycle after tx_start_o and keep it high until the byte is sent.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.regpkg_p.all;

entity regctrl_e is
  port (
    clk_i      : in  std_logic;                     -- system clock
    rst_i      : in  std_logic;                     -- asynchronous reset, active high
    rx_data_i  : in  std_logic_vector(7 downto 0);  -- byte from UART RX
    rx_valid_i : in  std_logic;                     -- 1-cycle strobe: rx_data_i valid
    tx_busy_i  : in  std_logic;                     -- UART TX is sending
    rdata_i    : in  std_logic_vector(7 downto 0);  -- read data from register file
    we_o       : out std_logic;                     -- write strobe to register file
    addr_o     : out std_logic_vector(3 downto 0);  -- register address
    wdata_o    : out std_logic_vector(7 downto 0);  -- write data
    tx_data_o  : out std_logic_vector(7 downto 0);  -- byte to UART TX
    tx_start_o : out std_logic;                     -- 1-cycle strobe: send tx_data_o
    err_o      : out std_logic                      -- 1-cycle pulse: invalid command
  );
end entity regctrl_e;
