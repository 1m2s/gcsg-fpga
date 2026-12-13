-------------------------------------------------------------------------------
-- regpkg_p : constants, types and helper functions for the register block
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

package regpkg_p is

  -- address space: 4-bit address -> 16 registers
  --   0x0 .. 0x7 : read/write configuration registers (stored here)
  --   0x8 .. 0xF : read-only status registers (values come from other blocks)
  constant NUM_RW_C : natural := 8;
  constant NUM_RO_C : natural := 8;

  type reg_array_t is array (natural range <>) of std_logic_vector(7 downto 0);
  subtype rw_array_t is reg_array_t(0 to NUM_RW_C - 1);
  subtype ro_array_t is reg_array_t(0 to NUM_RO_C - 1);

  -- register map (example - adapt to your team's design)
  constant ADDR_CTRL_C   : natural := 16#0#;  -- bit0 sine_en, bit1 stream_en, bit2 meas_start
  constant ADDR_FREQ_L_C : natural := 16#1#;  -- sine phase increment, low byte
  constant ADDR_FREQ_H_C : natural := 16#2#;  -- sine phase increment, high byte
  constant ADDR_AMPL_C   : natural := 16#3#;  -- sine amplitude
  constant ADDR_PHASE_C  : natural := 16#4#;  -- sine phase offset
  -- 0x5 .. 0x7 reserved (read/write)
  -- 0x8 STATUS, 0x9..0xC pendulum period byte 0..3, 0xD sine sample (read-only)

  -- reset values of the read/write registers
  constant RW_RESET_C : rw_array_t := (
    16#0# => x"00",   -- CTRL    : everything off
    16#1# => x"00",   -- FREQ_L
    16#2# => x"01",   -- FREQ_H  : phase increment 0x0100
    16#3# => x"7F",   -- AMPL    : half scale
    others => x"00");

  -- ASCII characters used by the command protocol
  constant CHAR_W_UP_C : std_logic_vector(7 downto 0) := x"57";  -- 'W'
  constant CHAR_W_LO_C : std_logic_vector(7 downto 0) := x"77";  -- 'w'
  constant CHAR_R_UP_C : std_logic_vector(7 downto 0) := x"52";  -- 'R'
  constant CHAR_R_LO_C : std_logic_vector(7 downto 0) := x"72";  -- 'r'
  constant CHAR_CR_C   : std_logic_vector(7 downto 0) := x"0D";  -- carriage return
  constant CHAR_LF_C   : std_logic_vector(7 downto 0) := x"0A";  -- line feed
  constant CHAR_SP_C   : std_logic_vector(7 downto 0) := x"20";  -- space

  function is_hex     (c : std_logic_vector(7 downto 0)) return boolean;
  function hex_to_nib (c : std_logic_vector(7 downto 0)) return std_logic_vector;
  function nib_to_hex (n : std_logic_vector(3 downto 0)) return std_logic_vector;

end package regpkg_p;

package body regpkg_p is

  -- true for '0'..'9', 'A'..'F', 'a'..'f'
  function is_hex (c : std_logic_vector(7 downto 0)) return boolean is
    variable v : natural;
  begin
    v := to_integer(unsigned(c));
    return (v >= 16#30# and v <= 16#39#) or
           (v >= 16#41# and v <= 16#46#) or
           (v >= 16#61# and v <= 16#66#);
  end function;

  -- ASCII hex character -> 4-bit value (returns "0000" for non-hex input)
  function hex_to_nib (c : std_logic_vector(7 downto 0)) return std_logic_vector is
    variable v : natural;
  begin
    v := to_integer(unsigned(c));
    if v >= 16#30# and v <= 16#39# then
      return std_logic_vector(to_unsigned(v - 16#30#, 4));        -- '0'..'9'
    elsif v >= 16#41# and v <= 16#46# then
      return std_logic_vector(to_unsigned(v - 16#41# + 10, 4));   -- 'A'..'F'
    elsif v >= 16#61# and v <= 16#66# then
      return std_logic_vector(to_unsigned(v - 16#61# + 10, 4));   -- 'a'..'f'
    else
      return "0000";
    end if;
  end function;

  -- 4-bit value -> ASCII hex character ('0'..'9', 'A'..'F')
  function nib_to_hex (n : std_logic_vector(3 downto 0)) return std_logic_vector is
    variable v : natural;
  begin
    v := to_integer(unsigned(n));
    if v < 10 then
      return std_logic_vector(to_unsigned(16#30# + v, 8));
    else
      return std_logic_vector(to_unsigned(16#41# + v - 10, 8));
    end if;
  end function;

end package body regpkg_p;
