--! @file  tb_reg_file.vhd
--! @brief  Self-checking testbench of the register file
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;
LIBRARY work;
  USE work.gcsg_pkg.ALL;

--! @brief Testbench has no ports
ENTITY tb_reg_file_e IS
END tb_reg_file_e;

--! @brief Clock, stimulus, change counter and checks for reg_file_e
ARCHITECTURE tb_reg_file_a OF tb_reg_file_e IS

  CONSTANT clk_period_c : time := 8 ns; --! 125 MHz
  CONSTANT settle_c : time := 1 ns; --! wait before a check
  --addresses are written here again so a wrong address in the package is found
  CONSTANT addr_id_tb_c : reg_addr_t := x"00"; --! expected address of ID
  CONSTANT addr_ctrl_tb_c : reg_addr_t := x"01"; --! expected address of CTRL
  --! the first address without a register
  CONSTANT addr_unused_tb_c : reg_addr_t := x"02";
  --! the highest address, it has no register
  CONSTANT addr_highest_tb_c : reg_addr_t := x"FF";
  CONSTANT id_value_tb_c : reg_data_t := x"47"; --! expected content of ID
  CONSTANT margin_c : positive := 3; --! extra rising edges after an event

  -- starts at 0 an initial value is allowed because a testbench is never synthesized
  SIGNAL clk_s : std_logic := '0'; --! clock 
  -- reset is 1 so the simulation begins in reset
  SIGNAL rst_s : std_logic := '1'; --! reset 
  --address_s drives addr_i it starts with the constant of address x"00" so its there from 0ns
  SIGNAL address_s : reg_addr_t := addr_id_tb_c; --! wire for addr_i
  --write_value_s drives write_data_i, starts all '0'
  SIGNAL write_value_s : reg_data_t := (OTHERS => '0'); --! wire for write_data_i
  -- write_pulse_s drives write_enable_i, starts '0'
  SIGNAL write_pulse_s : std_logic := '0'; --! wire for write_enable_i

  --wires for the decoder outputs no intital value until the dut drives them
  --an output that is not joined stays U and T1 fails
  SIGNAL read_value_s : reg_data_t; --! wire for read_data_o
  SIGNAL register_found_s : std_logic; --! wire for addr_ok_o
  SIGNAL write_allowed_s : std_logic; --! wire for writable_o


  SIGNAL settings_s : ctrl_bits_t; --! wires for the four setting bits: amplitude_select_o (bit 3), requency_select_o, baud_select_o, stream_enable_o (bit 0)
  -- setting_prev_s holds what settings_s was at the rising edge before, it starts 0000(ther reset value)
  SIGNAL settings_prev_s : ctrl_bits_t := (OTHERS => '0');   --! settings_s as it was read at the rising edge before
  --the monitor counter, natural is a whole number from 0 up
  SIGNAL change_count_s : natural := 0; --! changes of settings_s since 0 ns
  --goes to '1' at the end and stops the clock
  SIGNAL sim_end_s : std_logic := '0'; --! stops the clock

BEGIN

  -- The wires are not named like signals inside the dut: ctrl_s,
  -- addr_ok_s, writable_s and read_data_s are names in reg_file. so the waveform viewer never shows two things with one name

  --! @brief Puts the DUT into the tb, it has no generics. Each setting
  --! bit goes to one bit of settings_s, the bit number is its place in
  --! CTRL.
  dut : reg_file_e --instance of component reg_file_e with the label dut
    PORT MAP( --note; left of => is the port of reg_file , right is the testbench wire
      clk_i => clk_s,
      rst_i => rst_s,
      addr_i => address_s,
      write_data_i => write_value_s,
      write_enable_i => write_pulse_s,
      read_data_o => read_value_s,
      addr_ok_o => register_found_s,
      writable_o => write_allowed_s,
      stream_enable_o => settings_s(0),
      baud_select_o => settings_s(1),
      frequency_select_o => settings_s(2),
      amplitude_select_o => settings_s(3)
    );

  --! @brief Clock until sim_end_s is set, then stop
  clk_p : PROCESS --no sensitivty list so it runs from top to bottom and stop only at a wait
  BEGIN
    WHILE (sim_end_s = '0') LOOP --repeats as long as sim_end_s is '0'
      clk_s <= '0';
      WAIT FOR clk_period_c / 2;
      clk_s <= '1';
      WAIT FOR clk_period_c / 2;
    END LOOP;
      --0 for 4 ns then 1 for 4 ns so rising edges are at 4 + 8k
    WAIT; --a wait with nothing after it waits forever with no clock changes the simulator ends it
  END PROCESS clk_p;

  --! @brief Counts the rising edges at which the four setting bits are
  --! read with another value than at the rising edge before
  --note the FF of the DUT changes a moment after its rising edge so at the 
  --rising edge of a write, count_p still reads the oldbits it sees the new ones the next
  --risign edge thats why a change after 44ns is counter at 52ns(+8ns)
  count_p : PROCESS(clk_s) --process runs eachtime clk_s changes
  BEGIN
    IF (clk_s'event AND clk_s = '1') THEN 
      -- /= means not equal 
      -- compares the four bits now with the four bits stored at the rising edge before
      IF (settings_s /= settings_prev_s) THEN 
        change_count_s <= change_count_s + 1; -- if they difer counter goes up by one
      END IF;
      --stores the bits of now for the next comparison 
      -- the line is outside the inner if so it runs every rising edge
      settings_prev_s <= settings_s; 
      END IF;
  END PROCESS count_p;

  --! @brief Writes the registers and checks the seven outputs
  stim_p : PROCESS --the stimulus process, no sensitivity list

  --variables change at once
    VARIABLE pass_v : integer := 0; --! passed checks
    VARIABLE fail_v : integer := 0; --! failed checks

    --! @brief One check: assertion plus counter
    --ok is true or false, when its false it prints msg_i with the severity error
    PROCEDURE check (ok_i : IN boolean; msg_i : IN string) IS
    BEGIN
      ASSERT ok_i REPORT msg_i SEVERITY error; --when false it prints
      --counts the check as passed or failed
      IF ok_i THEN
        pass_v := pass_v + 1;
      ELSE
        fail_v := fail_v + 1;
      END IF;
    END PROCEDURE check;

    --! @brief Checks the seven outputs, one check per output. bits_i is
    --! the four setting bits: amplitude, frequency, baud, stream.
    --read_i(8bits),found_i,allowed_i(one bit each),bits_i(4bits),msg_i
    PROCEDURE check_outputs (read_i : IN reg_data_t; found_i : IN std_logic;
      allowed_i : IN std_logic; bits_i : IN ctrl_bits_t;
      msg_i : IN string) IS
    BEGIN 
    --three checks: the wire equals the expected value. 
    --& joins two texts 
      check(read_value_s = read_i, msg_i & ": read_data_o");
      check(register_found_s = found_i, msg_i & ": addr_ok_o");
      check(write_allowed_s = allowed_i, msg_i & ": writable_o");
    -- four checks one per setting bit 
      check(settings_s(0) = bits_i(0), msg_i & ": stream_enable_o");
      check(settings_s(1) = bits_i(1), msg_i & ": baud_select_o");
      check(settings_s(2) = bits_i(2), msg_i & ": frequency_select_o");
      check(settings_s(3) = bits_i(3), msg_i & ": amplitude_select_o");
    END PROCEDURE check_outputs;

    --expected value and n_i the number of rising edges to check
    --! @brief Checks the seven outputs after each of n_i rising edges
    PROCEDURE check_edges (n_i : IN positive; read_i : IN reg_data_t;
      found_i : IN std_logic; allowed_i : IN std_logic;
      bits_i : IN ctrl_bits_t; msg_i : IN string) IS 
    BEGIN
      FOR i IN 1 TO n_i LOOP --repeat n_i times
        WAIT UNTIL clk_s = '1'; --rising edge
        WAIT FOR settle_c; --wait 1ns then checks all seven outputs
        check_outputs(read_i, found_i, allowed_i, bits_i, msg_i);
      END LOOP;
    END PROCEDURE check_edges;

    --! @brief Checks the number of changes of the four bits since 0 ns
    PROCEDURE check_count (count_i : IN natural; msg_i : IN string) IS
    BEGIN
      --checks the monitor counter equals count_i
      check(change_count_s = count_i, msg_i & ": changes of the bits");
    END PROCEDURE check_count;

    --waits n_i rising edges then 1 ns without a check after it the time 
    -- is always rising edge + 1ns
    --! @brief Waits for n_i rising edges and settle_c, without a check
    PROCEDURE wait_edges (n_i : IN positive) IS 
    BEGIN
      FOR i IN 1 TO n_i LOOP
        WAIT UNTIL clk_s = '1';
      END LOOP;
      WAIT FOR settle_c;
    END PROCEDURE wait_edges;

    --! @brief Puts address_i on addr_i and value_i on write_data_i and
    --! sets write_enable_i to '1', all 2 ns after the call.
    --! write_enable_i is '1' for one clock period.
    PROCEDURE write_register (address_i : IN reg_addr_t;
      value_i : IN reg_data_t) IS --take the address and the value to write
    BEGIN
      WAIT FOR clk_period_c / 4; --2ns, called a ns after a rising egde so input changes 3ns after that edge
      address_s <= address_i; --puts address on the wire
      write_value_s <= value_i; --puts value on the wire
      --making the write pulse as we only write when write_enable_i is 1 at a rising edge
      --so we give a write enable pulse for 1 clock period 
      write_pulse_s <= '1', '0' AFTER clk_period_c; 
    END PROCEDURE write_register;

  BEGIN --start statment of stim_p(start of test)

    -- Times are for clk_period_c = 8 ns and margin_c = 3.
    -- Rising edges: 4, 12, 20, ... ns. A check is 1 ns after its edge.
    -- addr_i, write_data_i and write_enable_i change 3 ns after a rising
    -- edge and are read at the next one, 5 ns later.
    -- reg_file has two kinds of outputs. read_data_o, addr_ok_o and
    -- writable_o come from the address decoder: they follow addr_i at
    -- once, without a rising edge. The four setting bits come from the
    -- flip-flops of CTRL: they change only at a rising edge that reads a
    -- write pulse at the address of CTRL, or at a reset.
    -- Every check looks at all seven outputs. The four bits are written
    -- as in CTRL: amplitude, frequency, baud, stream (bits 3 to 0).
    -- Addresses: x"00" is ID, x"01" is CTRL, x"02" is the first address
    -- without a register, x"FF" is the highest address.
    -- Values written to CTRL: x"FC", x"0A", x"0F". The four bits are
    -- 1100, then 1010, then 1111. Every bit is '1' at least once, and any
    -- two bits differ after the first or the second write. So two bits
    -- that are swapped cannot pass. x"FC" has bits 7 to 4 at '1': they
    -- are not stored and read as '0'.
    -- A write that must not happen carries x"05" while the bits are 1010,
    -- so it would change every bit.
    -- count_p compares the four bits at every rising edge with the rising
    -- edge before and counts the changes. A change after the rising edge
    -- at x is counted at the next rising edge. The count runs from 0 ns.
    -- It guards the rising edges that have no check.
    -- Time comments: first the rising edge, then the action.

    -- T1: reset
    -- Does: reset is on from 0 ns to 23 ns. The address is x"00" (ID).
    -- Nothing is written.
    -- Expects: the four bits are 0000 at the rising edges 4, 12 and
    -- 20 ns. read_data_o is x"47", addr_ok_o is '1', writable_o is '0'.
    -- Why: requirement R05: stream off, 9600 baud, 1 kHz, full amplitude
    -- after a reset. Every later test starts from this known state. An
    -- output that is not joined is 'U' here.
    -- Finds: no reset branch in ctrl_write_p; reset value '1'; an output
    -- OPEN; a wrong content of ID; ID marked as writable.
    -- rising edges 4 to 20 ns, checks 5 to 21 ns

    --no of rising edges= 3 , read_data_o=id_value_tb_c=x"47" , addr_ok_o = 1 = a register is at x"00"
    -- writable_o = 0 = ID is read only , "0000"=the four setting bits = reset value  
    check_edges(3, id_value_tb_c, '1', '0', "0000", "T1: during the reset");
    WAIT FOR clk_period_c / 4; -- rising edge at 20 ns, now 23 ns
    rst_s <= '0'; --off at 23ns

    -- T2: an address without a register
    -- Does: the address goes from x"00" to x"02" at 31 ns.
    -- Expects: at 32 ns, before the next rising edge at 36 ns: addr_ok_o
    -- is '0', writable_o is '0', read_data_o is x"00".
    -- Why: requirement R01: only x"00" and x"01" have a register, and
    -- x"02" is the first address after them. cmd_dec needs addr_ok_o '0'
    -- for its error code E4. The answer comes without a rising edge
    -- (decision R9), so it can be used in the same clock period.
    -- Finds: addr_ok_o '1' in WHEN OTHERS; the default of addr_ok_s or of
    -- read_data_s taken out (the old '1' and x"47" stay); bit 1 of the
    -- address not decoded.
    wait_edges(1); -- rising edge at 28 ns, now 29 ns
    WAIT FOR clk_period_c / 4; -- rising edge at 28 ns, now 31 ns
    address_s <= addr_unused_tb_c; --so now the line gets x"02"
    WAIT FOR settle_c; -- 32 ns, no rising edge since the address changed
    --regfile gives x"00" for every address with no reg
    -- reg not found '0'
    -- not writable '0'
    -- bits r 0000 since nothing was written to them 
    check_outputs(x"00", '0', '0', "0000", "T2: address without a register"); 

  
    -- T3: write to CTRL
    -- Does: x"FC" is written to x"01", the pulse is read at 44 ns. Then
    -- x"0A" is written, the pulse is read at 60 ns.
    -- Expects: at 43 ns, 1 ns before the rising edge: the bits are still
    -- 0000, but addr_ok_o and writable_o are '1' already. After 44 ns the
    -- bits are 1100 and read_data_o is x"0C". After 60 ns the bits are
    -- 1010 and read_data_o is x"0A".
    -- Why: this is the basic job of the block. A write loads all four
    -- bits at the rising edge that reads the pulse, not earlier. Each bit
    -- goes to its own output (CTRL bit 0 is STREAM, 1 BAUD, 2 FREQ,
    -- 3 AMP). The read value follows the flip-flops, and bits 7 to 4 read
    -- as '0' (R09: 8 bits, 4 of them stored).
    -- Finds: two outputs swapped; a wrong bit number in the package; the
    -- wrong 4 bits of write_data_i stored; a write at the falling edge;
    -- ctrl_s not in the sensitivity list of addr_decode_p; bits 7 to 4 of
    -- the read value not '0'; writable_o not '1' for CTRL.
    wait_edges(1); -- rising edge at 36 ns, now 37 ns
    -- rising edge at 36 ns, address, value and '1' at 39 ns
    write_register(addr_ctrl_tb_c, x"FC");
    -- 1 ns before the rising edge at 44 ns, which reads the pulse
    WAIT FOR clk_period_c / 2; -- rising edge at 36 ns, now 43 ns
    check_outputs(x"00", '1', '1', "0000", "T3: before the rising edge");
    -- rising edge at 44 ns, check at 45 ns
    check_edges(1, x"0C", '1', '1', "1100", "T3: first write");
    wait_edges(1); -- rising edge at 52 ns, now 53 ns
    -- rising edge at 52 ns, value and '1' at 55 ns
    write_register(addr_ctrl_tb_c, x"0A");
    -- rising edge at 60 ns, check at 61 ns
    check_edges(1, x"0A", '1', '1', "1010", "T3: second write");

    -- T4: no write pulse
    -- Does: the address stays x"01". write_data_i goes to x"05" at 63 ns,
    -- write_enable_i goes back to '0' at the same time.
    -- Expects: the bits stay 1010 and read_data_o stays x"0A" at the
    -- rising edges 68 to 92 ns. 2 changes of the bits since 0 ns.
    -- Why: requirement R04: a register keeps its value until a write or
    -- a reset. The address of CTRL alone must not write.
    -- Finds: a write without write_enable_i; AND typed as OR in the
    -- write condition.
    WAIT FOR clk_period_c / 4; -- rising edge at 60 ns, now 63 ns
    write_value_s <= x"05";
    -- rising edges 68 to 92 ns, checks 69 to 93 ns
    check_edges(1 + margin_c, x"0A", '1', '1', "1010",
                "T4: no write pulse");
    check_count(2, "T4");

    -- T5: write pulse at another address
    -- Does: a write pulse with x"05" comes at x"00" (ID), it is read at
    -- 100 ns. Then one comes at x"FF", it is read at 116 ns.
    -- Expects: the bits stay 1010. At x"00": read_data_o is x"47",
    -- addr_ok_o '1', writable_o '0'. At x"FF": x"00", '0', '0'.
    -- Why: requirement R03: a write changes only the register at its
    -- address. ID is read only. cmd_dec gives no pulse in these cases
    -- (E6, E4); reg_file must be safe without that.
    -- Finds: a write without the address condition; a write when
    -- addr_ok_o is '1'; a write at every address but x"00"; the value of
    -- CTRL read at an address without a register.
    -- rising edge at 92 ns, address and '1' at 95 ns
    write_register(addr_id_tb_c, x"05");
    -- rising edge at 100 ns, check at 101 ns
    check_edges(1, id_value_tb_c, '1', '0', "1010",
                "T5: write pulse at ID");
    wait_edges(1); -- rising edge at 108 ns, now 109 ns
    -- rising edge at 108 ns, address and '1' at 111 ns
    write_register(addr_highest_tb_c, x"05");
    -- rising edge at 116 ns, check at 117 ns
    check_edges(1, x"00", '0', '0', "1010", "T5: write pulse at x""FF""");

    -- T6: reset and write in the same clock period
    -- Does: x"0F" is written to x"01", read at 132 ns: all four bits are
    -- '1'. At 143 ns the reset comes on, together with a new write pulse
    -- for x"0F". The pulse is read at 148 ns, the reset is still on. It
    -- stays on to the end.
    -- Expects: the bits are 1111 before. At 144 ns, before the rising
    -- edge at 148 ns: 0000 and read_data_o x"00". After 148 ns: still
    -- 0000. 4 changes of the bits since 0 ns.
    -- Why: requirements R06 and V13: a reset wins over a write in the
    -- same clock period. It is an asynchronous reset (it works without a
    -- rising edge). All four bits are '1' before, so each of them shows
    -- the reset.
    -- Finds: a synchronous reset; rst_i not in the sensitivity list of
    -- ctrl_write_p; the clock branch in front of the reset branch (the
    -- write would win at 148 ns).
    wait_edges(1); -- rising edge at 124 ns, now 125 ns
    -- rising edge at 124 ns, address, value and '1' at 127 ns
    write_register(addr_ctrl_tb_c, x"0F");
    -- rising edge at 132 ns, check at 133 ns
    check_edges(1, x"0F", '1', '1', "1111", "T6: before the reset");
    wait_edges(1); -- rising edge at 140 ns, now 141 ns
    -- rising edge at 140 ns, '1' and the reset at 143 ns
    write_register(addr_ctrl_tb_c, x"0F");
    rst_s <= '1';
    WAIT FOR settle_c; -- 144 ns, no rising edge since the reset
    check_outputs(x"00", '1', '1', "0000", "T6: reset not at once");
    -- rising edge at 148 ns, check at 149 ns
    check_edges(1, x"00", '1', '1', "0000", "T6: write in the reset");
    check_count(4, "T6");

    -- Result, still at 149 ns
    IF (fail_v = 0) THEN
      REPORT "Everything is fine: " & integer'image(pass_v)
             & " checks passed" SEVERITY note;
    ELSE
      REPORT integer'image(fail_v) & " of "
             & integer'image(pass_v + fail_v)
             & " checks failed" SEVERITY error;
    END IF;

    -- Stop the clock, the simulation then ends by itself
    sim_end_s <= '1';
    WAIT;
  END PROCESS stim_p;

END tb_reg_file_a;