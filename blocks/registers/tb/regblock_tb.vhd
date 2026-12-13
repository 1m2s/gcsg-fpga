-------------------------------------------------------------------------------
-- regblock_tb : self-checking testbench for regblock_e
--   - drives ASCII commands like a UART RX would (rx_data/rx_valid strobe)
--   - models a UART TX (busy for TX_BUSY_CYC_C cycles per byte) and records
--     every transmitted byte
--   - keeps a model of the expected register contents and compares ALL
--     registers after every command (checks that only one register changes)
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.regpkg_p.all;

entity regblock_tb is
end entity regblock_tb;

architecture sim of regblock_tb is

  constant CLK_PERIOD_C  : time    := 20 ns;  -- 50 MHz
  constant TX_BUSY_CYC_C : natural := 10;     -- short "UART byte time" for simulation

  signal clk_s      : std_logic := '0';
  signal rst_s      : std_logic := '1';
  signal rx_data_s  : std_logic_vector(7 downto 0) := (others => '0');
  signal rx_valid_s : std_logic := '0';
  signal tx_busy_s  : std_logic := '0';
  signal tx_data_s  : std_logic_vector(7 downto 0);
  signal tx_start_s : std_logic;
  signal ro_regs_s  : ro_array_t := (others => x"00");
  signal rw_regs_s  : rw_array_t;
  signal err_s      : std_logic;

  signal sim_done_s : boolean := false;

  -- recorded TX output
  type byte_log_t is array (0 to 255) of std_logic_vector(7 downto 0);
  signal tx_log_s : byte_log_t := (others => x"00");
  signal tx_cnt_s : natural := 0;
  signal err_cnt_s : natural := 0;

begin

  dut : entity work.regblock_e(regblock_a)
    port map (
      clk_i      => clk_s,
      rst_i      => rst_s,
      rx_data_i  => rx_data_s,
      rx_valid_i => rx_valid_s,
      tx_busy_i  => tx_busy_s,
      tx_data_o  => tx_data_s,
      tx_start_o => tx_start_s,
      ro_regs_i  => ro_regs_s,
      rw_regs_o  => rw_regs_s,
      err_o      => err_s
    );

  -- clock, stops when the test is finished
  clk_p : process
  begin
    while not sim_done_s loop
      clk_s <= '0'; wait for CLK_PERIOD_C / 2;
      clk_s <= '1'; wait for CLK_PERIOD_C / 2;
    end loop;
    wait;
  end process clk_p;

  -- UART TX model: busy goes high the cycle after tx_start, byte is recorded
  tx_model_p : process
  begin
    wait until rising_edge(clk_s);
    if tx_start_s = '1' then
      assert tx_busy_s = '0'
        report "tx_start while TX busy" severity error;
      tx_log_s(tx_cnt_s) <= tx_data_s;
      tx_cnt_s           <= tx_cnt_s + 1;
      tx_busy_s          <= '1';
      for i in 1 to TX_BUSY_CYC_C loop
        wait until rising_edge(clk_s);
        assert tx_start_s = '0'
          report "tx_start while TX busy" severity error;
      end loop;
      tx_busy_s <= '0';
    end if;
  end process tx_model_p;

  -- count error pulses, and check that err_o is never high 2 cycles in a row
  err_mon_p : process
    variable last_v : std_logic := '0';
  begin
    wait until rising_edge(clk_s);
    if err_s = '1' then
      err_cnt_s <= err_cnt_s + 1;
      assert last_v = '0' report "err_o longer than 1 cycle" severity error;
    end if;
    last_v := err_s;
  end process err_mon_p;

  stim_p : process
    variable exp_v    : rw_array_t;  -- expected register contents
    variable errors_v : natural := 0;
    variable cnt0_v   : natural;

    procedure check (cond : boolean; msg : string) is
    begin
      if not cond then
        errors_v := errors_v + 1;
        report "FAIL: " & msg severity error;
      end if;
    end procedure;

    function to_hex (v : std_logic_vector(7 downto 0)) return string is
      constant H : string(1 to 16) := "0123456789ABCDEF";
    begin
      return H(to_integer(unsigned(v(7 downto 4))) + 1) &
             H(to_integer(unsigned(v(3 downto 0))) + 1);
    end function;

    -- send one byte like the UART RX: 1-cycle valid strobe, then a gap
    procedure send_byte (b : std_logic_vector(7 downto 0)) is
    begin
      wait until rising_edge(clk_s);
      rx_data_s  <= b;
      rx_valid_s <= '1';
      wait until rising_edge(clk_s);
      rx_valid_s <= '0';
      for i in 1 to 5 loop
        wait until rising_edge(clk_s);
      end loop;
    end procedure;

    procedure send_str (s : string) is
    begin
      for i in s'range loop
        send_byte(std_logic_vector(to_unsigned(character'pos(s(i)), 8)));
      end loop;
    end procedure;

    -- compare all RW registers with the model
    procedure check_regs (msg : string) is
    begin
      for i in 0 to NUM_RW_C - 1 loop
        check(rw_regs_s(i) = exp_v(i),
              msg & ": reg " & integer'image(i) & " is " & to_hex(rw_regs_s(i)) &
              ", expected " & to_hex(exp_v(i)));
      end loop;
    end procedure;

    -- read a register over the protocol and check the 4-byte reply
    procedure read_check (addr : character; exp : std_logic_vector(7 downto 0)) is
      variable start_v : natural;
      variable exp_s   : string(1 to 2);
    begin
      start_v := tx_cnt_s;
      send_str("R" & addr);
      -- wait for 4 reply bytes (with timeout)
      for i in 1 to 200 loop
        wait until rising_edge(clk_s);
        exit when tx_cnt_s >= start_v + 4;
      end loop;
      check(tx_cnt_s = start_v + 4, "read " & addr & ": expected 4 reply bytes");
      exp_s := to_hex(exp);
      check(tx_log_s(start_v)     = std_logic_vector(to_unsigned(character'pos(exp_s(1)), 8)) and
            tx_log_s(start_v + 1) = std_logic_vector(to_unsigned(character'pos(exp_s(2)), 8)),
            "read " & addr & ": reply " & to_hex(tx_log_s(start_v)) & " " &
            to_hex(tx_log_s(start_v + 1)) & " (ASCII), expected """ & exp_s & """");
      check(tx_log_s(start_v + 2) = CHAR_CR_C and tx_log_s(start_v + 3) = CHAR_LF_C,
            "read " & addr & ": reply must end with CR LF");
    end procedure;

    constant HEXC : string(1 to 16) := "0123456789ABCDEF";
    variable val_v : std_logic_vector(7 downto 0);

  begin
    ---------------------------------------------------------------------------
    report "T1: reset values";
    rst_s <= '1';   -- assert reset
    wait for 5 * CLK_PERIOD_C;
    rst_s <= '0';   -- release reset
    wait until rising_edge(clk_s);
    exp_v := RW_RESET_C;
    check_regs("T1 after reset");
    read_check('3', x"7F");                 -- AMPL reset value
    read_check('2', x"01");                 -- FREQ_H reset value

    ---------------------------------------------------------------------------
    report "T2: write and read back every RW register";
    for i in 0 to NUM_RW_C - 1 loop
      val_v := std_logic_vector(to_unsigned(16#A0# + i * 3, 8));
      send_str("W" & HEXC(i + 1) & to_hex(val_v));
      exp_v(i) := val_v;
      check_regs("T2 write reg " & integer'image(i));  -- only reg i changed
    end loop;
    for i in 0 to NUM_RW_C - 1 loop
      read_check(HEXC(i + 1), exp_v(i));
    end loop;

    ---------------------------------------------------------------------------
    report "T3: lower-case command and hex digits";
    send_str("w5c3");
    exp_v(5) := x"C3";
    check_regs("T3");
    read_check('5', x"C3");

    ---------------------------------------------------------------------------
    report "T4: read-only registers 0x8..0xF";
    for i in 0 to NUM_RO_C - 1 loop
      ro_regs_s(i) <= std_logic_vector(to_unsigned(16#10# * i + 16#05#, 8));
    end loop;
    wait until rising_edge(clk_s);
    for i in 0 to NUM_RO_C - 1 loop
      read_check(HEXC(i + 9), std_logic_vector(to_unsigned(16#10# * i + 16#05#, 8)));
    end loop;

    ---------------------------------------------------------------------------
    report "T5: write to read-only address is rejected";
    cnt0_v := err_cnt_s;
    send_str("W9FF");                       -- 'F' 'F' arrive in IDLE -> 2 more errors
    check(err_cnt_s >= cnt0_v + 1, "T5: err_o not pulsed");
    check_regs("T5 (nothing may change)");

    ---------------------------------------------------------------------------
    report "T6: invalid characters abort the command";
    cnt0_v := err_cnt_s;
    send_str("W0G");                        -- 'G' is not hex
    check(err_cnt_s = cnt0_v + 1, "T6a: expected exactly 1 error");
    check_regs("T6a");
    cnt0_v := err_cnt_s;
    send_str("X");                          -- unknown command
    check(err_cnt_s = cnt0_v + 1, "T6b: expected exactly 1 error");
    cnt0_v := err_cnt_s;
    send_str("RZ");                         -- invalid read address
    check(err_cnt_s = cnt0_v + 1, "T6c: expected exactly 1 error");
    -- after errors, a normal command must work again
    send_str("W155");
    exp_v(1) := x"55";
    check_regs("T6 recovery");

    ---------------------------------------------------------------------------
    report "T7: CR, LF and spaces between commands are ignored";
    cnt0_v := err_cnt_s;
    send_str("W266" & CR & LF & " W377" & CR & LF);
    exp_v(2) := x"66";
    exp_v(3) := x"77";
    check(err_cnt_s = cnt0_v, "T7: CR/LF/space must not cause errors");
    check_regs("T7");

    ---------------------------------------------------------------------------
    report "T8: reset in the middle of a command";
    send_str("W4");                         -- incomplete command
    rst_s <= '1';   -- assert reset
    wait for 3 * CLK_PERIOD_C;
    rst_s <= '0';   -- release reset
    wait until rising_edge(clk_s);
    exp_v := RW_RESET_C;
    check_regs("T8 after reset");
    send_str("W4AB");                       -- FSM must start in IDLE again
    exp_v(4) := x"AB";
    check_regs("T8 command after reset");

    ---------------------------------------------------------------------------
    if errors_v = 0 then
      report "=== ALL TESTS PASSED ===" severity note;
    else
      report "=== " & integer'image(errors_v) & " CHECK(S) FAILED ===" severity error;
    end if;
    sim_done_s <= true;
    wait;
  end process stim_p;

end architecture sim;
