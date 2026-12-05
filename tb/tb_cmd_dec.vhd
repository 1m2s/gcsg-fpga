--! @file  tb_cmd_dec.vhd
--! @brief  Self-checking testbench of the command decoder
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;
  USE ieee.numeric_std.ALL;
LIBRARY work;
  USE work.gcsg_pkg.ALL;

--! @brief Testbench has no ports
ENTITY tb_cmd_dec_e IS
END tb_cmd_dec_e;

--! @brief Clock, stimulus, pulse counters and checks for cmd_dec_e
ARCHITECTURE tb_cmd_dec_a OF tb_cmd_dec_e IS

  CONSTANT clk_period_c : time := 8 ns; --! 125 MHz
  CONSTANT settle_c : time := 1 ns; --! wait before a check
  CONSTANT error_none_tb_c : error_code_t := "000"; --! expected: no error
  CONSTANT error_e1_tb_c : error_code_t := "001"; --! expected code of E1
  CONSTANT error_e2_tb_c : error_code_t := "010"; --! expected code of E2
  CONSTANT error_e3_tb_c : error_code_t := "011"; --! expected code of E3
  CONSTANT error_e4_tb_c : error_code_t := "100"; --! expected code of E4
  CONSTANT error_e5_tb_c : error_code_t := "101"; --! expected code of E5
  CONSTANT error_e6_tb_c : error_code_t := "110"; --! expected code of E6
  --
  --! the characters next to 0 to 9, A to F and a to f, none is a digit:
  --! x"2F", x"3A", x"40", x"47", x"60", x"67"
  CONSTANT no_digits_tb_c : string := "/:@G`g";
  --! clock periods from one character to the next
  CONSTANT char_period_c : positive := 2;
  CONSTANT margin_c : positive := 3; --! extra rising edges after an event

  SIGNAL clk_s : std_logic := '0'; --! clock
  SIGNAL rst_s : std_logic := '1'; --! reset
  --
  --! wire for rx_data_i
  SIGNAL char_byte_s : uart_byte_t := (OTHERS => '0');
  SIGNAL char_pulse_s : std_logic := '0'; --! wire for rx_valid_i
  SIGNAL ack_pulse_s : std_logic := '0'; --! wire for reply_ack_i
  SIGNAL address_s : reg_addr_t; --! reg_addr_o, to addr_i of reg_file
  --
  --! reg_write_data_o, to write_data_i of reg_file
  SIGNAL write_value_s : reg_data_t;
  --! reg_write_enable_o, to write_enable_i of reg_file
  SIGNAL write_pulse_s : std_logic;
  --! read_data_o of reg_file, to reg_read_data_i
  SIGNAL read_value_s : reg_data_t;
  --! addr_ok_o of reg_file, to reg_addr_ok_i
  SIGNAL register_found_s : std_logic;
  --! writable_o of reg_file, to reg_writable_i
  SIGNAL write_allowed_s : std_logic;
  SIGNAL reply_waiting_s : std_logic; --! wire for reply_request_o
  SIGNAL reply_is_write_s : std_logic; --! wire for reply_write_o
  SIGNAL reply_address_s : reg_addr_t; --! wire for reply_addr_o
  SIGNAL reply_value_s : reg_data_t; --! wire for reply_data_o
  SIGNAL reply_code_s : error_code_t; --! wire for reply_error_o
  --
  --! the four setting bits of reg_file: amplitude_select_o (bit 3),
  --! frequency_select_o, baud_select_o, stream_enable_o (bit 0)
  SIGNAL settings_s : ctrl_bits_t;
  --! reply_request_o as it was read at the rising edge before
  SIGNAL request_prev_s : std_logic := '0';
  SIGNAL write_count_s : natural := 0; --! write pulses since 0 ns
  SIGNAL request_count_s : natural := 0; --! requests since 0 ns
  SIGNAL sim_end_s : std_logic := '0'; --! stops the clock

BEGIN

  -- The wires are not named like signals inside the two blocks:
  -- addr_s, write_data_s, reg_write_enable_s, reply_request_s and
  -- error_code_s are names in cmd_dec, ctrl_s, read_data_s, addr_ok_s and
  -- writable_s are names in reg_file.

  --! @brief Puts the DUT into the tb, it has no generics
  dut : cmd_dec_e
    PORT MAP(
      clk_i => clk_s,
      rst_i => rst_s,
      rx_data_i => char_byte_s,
      rx_valid_i => char_pulse_s,
      reg_read_data_i => read_value_s,
      reg_addr_ok_i => register_found_s,
      reg_writable_i => write_allowed_s,
      reply_ack_i => ack_pulse_s,
      reg_addr_o => address_s,
      reg_write_data_o => write_value_s,
      reg_write_enable_o => write_pulse_s,
      reply_request_o => reply_waiting_s,
      reply_write_o => reply_is_write_s,
      reply_addr_o => reply_address_s,
      reply_data_o => reply_value_s,
      reply_error_o => reply_code_s
    );

  --! @brief The real register file answers the DUT and takes its writes.
  --! Each setting bit goes to one bit of settings_s, the bit number is
  --! its place in CTRL.
  regs : reg_file_e
    PORT MAP(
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
  clk_p : PROCESS
  BEGIN
    WHILE (sim_end_s = '0') LOOP
      clk_s <= '0';
      WAIT FOR clk_period_c / 2;
      clk_s <= '1';
      WAIT FOR clk_period_c / 2;
    END LOOP;
    WAIT;
  END PROCESS clk_p;

  --! @brief Counts the rising edges at which reg_write_enable_o is read
  --! as '1', and the rising edges at which reply_request_o is read as '1'
  --! after a '0' at the rising edge before
  count_p : PROCESS(clk_s)
  BEGIN
    IF (clk_s'event AND clk_s = '1') THEN
      IF (write_pulse_s = '1') THEN
        write_count_s <= write_count_s + 1;
      END IF;
      IF (reply_waiting_s = '1' AND request_prev_s = '0') THEN
        request_count_s <= request_count_s + 1;
      END IF;
      request_prev_s <= reply_waiting_s;
    END IF;
  END PROCESS count_p;

  --! @brief Sends the commands, takes the replies and checks the outputs
  stim_p : PROCESS

    VARIABLE pass_v : integer := 0; --! passed checks
    VARIABLE fail_v : integer := 0; --! failed checks

    --! One check: assertion plus counter
    PROCEDURE check (ok_i : IN boolean; msg_i : IN string) IS
    BEGIN
      ASSERT ok_i REPORT msg_i SEVERITY error;
      IF ok_i THEN
        pass_v := pass_v + 1;
      ELSE
        fail_v := fail_v + 1;
      END IF;
    END PROCEDURE check;

    --! @brief Checks reg_write_enable_o, reply_request_o and the four
    --! setting bits of reg_file: three checks. bits_i is the four bits:
    --! amplitude, frequency, baud, stream.
    PROCEDURE check_outputs (enable_i : IN std_logic;
      request_i : IN std_logic; bits_i : IN ctrl_bits_t;
      msg_i : IN string) IS
    BEGIN
      check(write_pulse_s = enable_i, msg_i & ": reg_write_enable_o");
      check(reply_waiting_s = request_i, msg_i & ": reply_request_o");
      check(settings_s = bits_i, msg_i & ": bits of CTRL");
    END PROCEDURE check_outputs;

    --! @brief Does these three checks after each of n_i rising edges
    PROCEDURE check_edges (n_i : IN positive; enable_i : IN std_logic;
      request_i : IN std_logic; bits_i : IN ctrl_bits_t;
      msg_i : IN string) IS
    BEGIN
      FOR i IN 1 TO n_i LOOP
        WAIT UNTIL clk_s = '1';
        WAIT FOR settle_c;
        check_outputs(enable_i, request_i, bits_i, msg_i);
      END LOOP;
    END PROCEDURE check_edges;

    --! @brief Checks the two outputs that reg_file reads at a write pulse
    PROCEDURE check_write (address_i : IN reg_addr_t;
      value_i : IN reg_data_t; msg_i : IN string) IS
    BEGIN
      check(address_s = address_i, msg_i & ": reg_addr_o");
      check(write_value_s = value_i, msg_i & ": reg_write_data_o");
    END PROCEDURE check_write;

    --! @brief Checks the four outputs of a reply without error
    PROCEDURE check_reply (write_i : IN std_logic;
      address_i : IN reg_addr_t; value_i : IN reg_data_t;
      msg_i : IN string) IS
    BEGIN
      check(reply_is_write_s = write_i, msg_i & ": reply_write_o");
      check(reply_address_s = address_i, msg_i & ": reply_addr_o");
      check(reply_value_s = value_i, msg_i & ": reply_data_o");
      check(reply_code_s = error_none_tb_c, msg_i & ": reply_error_o");
    END PROCEDURE check_reply;

    --! @brief Checks the error code of a reply with an error
    PROCEDURE check_error (code_i : IN error_code_t; msg_i : IN string) IS
    BEGIN
      check(reply_code_s = code_i, msg_i & ": reply_error_o");
    END PROCEDURE check_error;

    --! @brief Checks the two counts since 0 ns, one check per count
    PROCEDURE check_count (write_count_i : IN natural;
      request_count_i : IN natural; msg_i : IN string) IS
    BEGIN
      check(write_count_s = write_count_i, msg_i & ": write pulses");
      check(request_count_s = request_count_i, msg_i & ": requests");
    END PROCEDURE check_count;

    --! @brief Waits for n_i rising edges and settle_c, without a check
    PROCEDURE wait_edges (n_i : IN positive) IS
    BEGIN
      FOR i IN 1 TO n_i LOOP
        WAIT UNTIL clk_s = '1';
      END LOOP;
      WAIT FOR settle_c;
    END PROCEDURE wait_edges;

    --! @brief Plays uart_top: puts the characters of text_i on rx_data_i,
    --! one every char_period_c clock periods, each with rx_valid_i at '1'
    --! for one clock period. A character comes 3 ns after a rising edge.
    --! The procedure ends there, 5 ns before the rising edge that reads
    --! the last character.
    PROCEDURE send_text (text_i : IN string) IS
    BEGIN
      FOR i IN text_i'range LOOP
        wait_edges(char_period_c);
        WAIT FOR clk_period_c / 4;
        -- the number of the character in the ASCII table, as 8 bits
        char_byte_s <= std_logic_vector(
          to_unsigned(character'pos(text_i(i)), uart_data_bits_c));
        char_pulse_s <= '1', '0' AFTER clk_period_c;
      END LOOP;
    END PROCEDURE send_text;

    --! @brief Plays tx_seq: sets reply_ack_i to '1' for one clock period,
    --! 2 ns after the call
    PROCEDURE send_ack IS
    BEGIN
      WAIT FOR clk_period_c / 4;
      ack_pulse_s <= '1', '0' AFTER clk_period_c;
    END PROCEDURE send_ack;

  BEGIN

    -- Times are for clk_period_c = 8 ns, char_period_c = 2 and
    -- margin_c = 3.
    -- Rising edges: 4, 12, 20, ... ns. A check is 1 ns after its edge.
    -- The testbench plays the three neighbours of cmd_dec. send_text is
    -- uart_top, the instance regs is the real reg_file, send_ack is
    -- tx_seq. There is no baud timing: in the design a character takes
    -- 10 bit times, here one comes every 2 clock periods.
    -- A character and reply_ack_i change 3 ns after a rising edge and are
    -- read at the next one, 5 ns later.
    -- E = the rising edge that reads the pulse of CR. After E the FSM is
    -- in check_st for one clock period. A write without error: write
    -- pulse after E + 1, CTRL still old. Request after E + 2, CTRL new.
    -- A read or an error: request after E + 1.
    -- send_text ends 5 ns before E, so wait_edges(2) ends 1 ns after
    -- E + 1.
    -- An output is checked where its neighbour reads it.
    -- reg_write_enable_o and reply_request_o are checked at every rising
    -- edge that has a check (check_outputs). reg_addr_o and
    -- reg_write_data_o are checked in the clock period of the write pulse
    -- (check_write). reply_write_o, reply_addr_o and reply_data_o are
    -- checked in a reply without error (check_reply), reply_error_o in
    -- every reply.
    -- check_outputs also looks at the four setting bits of reg_file. They
    -- are written as in CTRL: amplitude, frequency, baud, stream.
    -- The rising edges while characters are sent have no check. The
    -- counts guard them: count_p counts every clock period with the
    -- write pulse and every start of a request, from 0 ns on. A reset
    -- does not clear the counts. A request is counted one rising edge
    -- after it starts, so every test ends with one more rising edge.
    -- Characters are given as text. CR and LF are the names of x"0D" and
    -- x"0A" in the type character.
    -- Time comments: first the rising edge, then the action.

    -- T1: reset
    -- Does: reset is on from 0 ns to 23 ns. Nothing is sent.
    -- Expects: no write pulse and no request at the rising edges 4, 12
    -- and 20 ns, the bits of CTRL are 0000. The six other outputs have
    -- their reset values: address x"00", value x"00", reply to a read, no
    -- error. reply_data_o is x"47": reg_file reads ID at address x"00".
    -- Why: every later test starts from this known state. An output that
    -- is not joined is 'U' here. The registers of the address, the value,
    -- the command letter and the error code are loaded by every command,
    -- so only this test sees their reset.
    -- Finds: no reset branch in addr_p, write_data_p, command_letter_p or
    -- error_code_p; a wrong reset value there; an output OPEN; the reset
    -- state reply_st.
    -- rising edges 4 to 20 ns, checks 5 to 21 ns
    check_edges(3, '0', '0', "0000", "T1: during the reset");
    check_write(x"00", x"00", "T1: during the reset"); -- still 21 ns
    check_reply('0', x"00", x"47", "T1: during the reset");
    WAIT FOR clk_period_c / 4; -- rising edge at 20 ns, now 23 ns
    rst_s <= '0';

    -- T2: write to CTRL
    -- Does: W0109 and CR are sent. CR is read at E = 124 ns.
    -- Expects: after E + 1 (132 ns) the write pulse is '1', reg_addr_o is
    -- x"01", reg_write_data_o is x"09" and CTRL is still 0000. After
    -- E + 2 (140 ns) the pulse is '0', CTRL is 1001 and the request is
    -- '1': reply to a write, x"01", x"09", no error. After the
    -- acknowledge (read at 148 ns) the request is '0'. 1 write pulse, 1
    -- request.
    -- Why: this is the basic job of the block (C01). A setting changes
    -- only after the whole command is checked (C03): CTRL is still 0000
    -- one clock period after CR, and there is one write pulse. Address
    -- and value are stable in the clock period of the pulse. The reply
    -- gives the value that the register holds. x"09" is in the range
    -- of CTRL: the bits 7 to 4 are '0'. 9 is the last digit of 0 to 9.
    -- Finds: no write pulse; a pulse of two clock periods; the request in
    -- write_st; digits shifted the wrong way; 9 not a digit; the range
    -- check also looks at bit 3.
    -- rising edge at 116 ns, CR at 119 ns
    send_text("W0109" & CR);
    wait_edges(2); -- rising edge at 132 ns, now 133 ns
    check_outputs('1', '0', "0000", "T2: write pulse");
    check_write(x"01", x"09", "T2: write pulse");
    -- rising edge at 140 ns, check at 141 ns
    check_edges(1, '0', '1', "1001", "T2: reply");
    check_reply('1', x"01", x"09", "T2: reply");
    send_ack; -- rising edge at 140 ns, '1' at 143 ns
    -- rising edge at 148 ns, check at 149 ns
    check_edges(1, '0', '0', "1001", "T2: after the acknowledge");
    check_count(1, 1, "T2");

    -- T3: lower case
    -- Does: w010a and CR are sent (CR read at 252 ns), then r00 and CR
    -- (CR read at 340 ns).
    -- Expects: write pulse with x"01" and x"0A", CTRL goes from 1001 to
    -- 1010, reply to a write, x"01", x"0A". The read has its request
    -- already after E + 1 (348 ns): reply to a read, x"00", x"47", no
    -- write pulse. 2 write pulses, 3 requests.
    -- Why: letters may be upper or lower case (specification). a is the
    -- first letter of a to f, f is in T12. A read (C02) needs no write
    -- state, so its request comes one clock period earlier. ID is read
    -- only, but a read of it is no error.
    -- Finds: w or r not known; a to f not digits; the + 9 of the letters
    -- wrong; a wrong character code of w, r or a in the package; a read
    -- that goes to write_st; the check of read only also done for a
    -- read; the counter not cleared after a command.
    -- rising edge at 244 ns, CR at 247 ns
    send_text("w010a" & CR);
    wait_edges(2); -- rising edge at 260 ns, now 261 ns
    check_outputs('1', '0', "1001", "T3: write pulse");
    check_write(x"01", x"0A", "T3: write pulse");
    -- rising edge at 268 ns, check at 269 ns
    check_edges(1, '0', '1', "1010", "T3: reply to w");
    check_reply('1', x"01", x"0A", "T3: reply to w");
    send_ack; -- rising edge at 268 ns, '1' at 271 ns
    -- rising edge at 332 ns, CR at 335 ns
    send_text("r00" & CR);
    wait_edges(2); -- rising edge at 348 ns, now 349 ns
    check_outputs('0', '1', "1010", "T3: reply to r");
    check_reply('0', x"00", x"47", "T3: reply to r");
    send_ack; -- rising edge at 348 ns, '1' at 351 ns
    -- rising edge at 356 ns, check at 357 ns
    check_edges(1, '0', '0', "1010", "T3: after the acknowledge");
    check_count(2, 3, "T3");

    -- T4: too long
    -- Does: W010F5 and CR are sent: 6 characters, a valid write plus one
    -- digit. Then XGGGGGGG and CR: 8 characters, the letter is unknown
    -- and no character after it is a digit.
    -- Expects: the request after E + 1 with E3, both times (484 ns and
    -- 644 ns). No write pulse, CTRL stays 1010. 2 write pulses, 5
    -- requests.
    -- Why: a command has at most 5 characters (C10), 6 is the first
    -- number that is too long (V03). "Too long" is the first check, so E3
    -- wins over E1 and E2. The counter stops at 6: with 8 characters a
    -- counter of 3 bits that does not stop would be back at 0.
    -- Finds: the counter stops at 5 (W010F5 then gets E5); "most
    -- characters" is 6 in the package; no check of "too long"; E3 and E1
    -- swapped; a write with an error that still gets its write pulse;
    -- the error code not stored; the counter does not stop (the
    -- simulation stops with a bound check failure).
    -- rising edge at 468 ns, CR at 471 ns
    send_text("W010F5" & CR);
    wait_edges(2); -- rising edge at 484 ns, now 485 ns
    check_outputs('0', '1', "1010", "T4: 6 characters");
    check_error(error_e3_tb_c, "T4: 6 characters");
    send_ack; -- rising edge at 484 ns, '1' at 487 ns
    -- rising edge at 628 ns, CR at 631 ns
    send_text("XGGGGGGG" & CR);
    wait_edges(2); -- rising edge at 644 ns, now 645 ns
    check_outputs('0', '1', "1010", "T4: 8 characters");
    check_error(error_e3_tb_c, "T4: 8 characters");
    send_ack; -- rising edge at 644 ns, '1' at 647 ns
    -- rising edge at 652 ns, check at 653 ns
    check_edges(1, '0', '0', "1010", "T4: after the acknowledge");
    check_count(2, 5, "T4");

    -- T5: unknown letter and wrong length
    -- Does: three commands are sent, each with CR: R010 (a read with 4
    -- characters), X (one character, no command letter) and W020 (a
    -- write with 4 characters, to an address without a register).
    -- Expects: E2, E1, E2 (requests after 748, 796 and 892 ns). No write
    -- pulse, CTRL stays 1010. 2 write pulses, 8 requests.
    -- Why: C06 and C09. A read has 3 characters and a write 5: 4 is one
    -- too many for a read and one too few for a write (V03). X has also
    -- the wrong length: E1 is checked before E2. W020 has also an address
    -- without a register: E2 is checked before E4. R010 comes after the
    -- unknown letter of T4 and W020 after X: the letter of a new command
    -- must clear what the old one left.
    -- Finds: no check of the letter; no check of the length; /= typed as
    -- < or > in it; E1 and E2 swapped; E2 and E4 swapped; R or W does not
    -- clear command_unknown_s.
    -- rising edge at 732 ns, CR at 735 ns
    send_text("R010" & CR);
    wait_edges(2); -- rising edge at 748 ns, now 749 ns
    check_outputs('0', '1', "1010", "T5: R010");
    check_error(error_e2_tb_c, "T5: R010");
    send_ack; -- rising edge at 748 ns, '1' at 751 ns
    -- rising edge at 780 ns, CR at 783 ns
    send_text("X" & CR);
    wait_edges(2); -- rising edge at 796 ns, now 797 ns
    check_outputs('0', '1', "1010", "T5: X");
    check_error(error_e1_tb_c, "T5: X");
    send_ack; -- rising edge at 796 ns, '1' at 799 ns
    -- rising edge at 876 ns, CR at 879 ns
    send_text("W020" & CR);
    wait_edges(2); -- rising edge at 892 ns, now 893 ns
    check_outputs('0', '1', "1010", "T5: W020");
    check_error(error_e2_tb_c, "T5: W020");
    send_ack; -- rising edge at 892 ns, '1' at 895 ns
    -- rising edge at 900 ns, check at 901 ns
    check_edges(1, '0', '0', "1010", "T5: after the acknowledge");
    check_count(2, 8, "T5");

    -- T6: characters next to the digits
    -- Does: six writes to CTRL are sent, each W010, one more character
    -- and CR. The six characters are /, :, @, G, ` and g: x"2F", x"3A",
    -- x"40", x"47", x"60" and x"67". They stand in front of and behind
    -- 0 to 9, A to F and a to f.
    -- Expects: E2 six times (first request after 1012 ns, last after
    -- 1572 ns). No write pulse, CTRL stays 1010. 2 write pulses, 14
    -- requests.
    -- Why: boundary values of the digit decoder (V03). A command with a
    -- character that is no hexadecimal digit is rejected (C09) and
    -- changes nothing (C05). Here the character is a value digit, in T11
    -- it is an address digit. The first and the last digit of each range
    -- are in T2, T3, T9 and T12 (0, 9, A, F, a, f).
    -- Finds: the character code of 0, 9, A, F, a or f in the package
    -- wrong by one, so that one more character is a digit; AND typed as
    -- OR in a letter range; no check of the digits, or a check only for
    -- the address digits.
    FOR i IN no_digits_tb_c'range LOOP
      -- first pass: rising edge at 996 ns, CR at 999 ns. Every pass comes
      -- 14 clock periods (112 ns) after the one before.
      send_text("W010" & no_digits_tb_c(i) & CR);
      wait_edges(2); -- first pass: rising edge at 1012 ns, now 1013 ns
      check_outputs('0', '1', "1010", "T6: W010" & no_digits_tb_c(i));
      check_error(error_e2_tb_c, "T6: W010" & no_digits_tb_c(i));
      send_ack; -- first pass: rising edge at 1012 ns, '1' at 1015 ns
    END LOOP;
    -- rising edge at 1580 ns, check at 1581 ns
    check_edges(1, '0', '0', "1010", "T6: after the acknowledge");
    check_count(2, 14, "T6");

    -- T7: a byte without a pulse
    -- Does: R1 is sent. At 1623 ns rx_data_i goes to x"0D" (CR), and
    -- rx_valid_i stays '0'. After the rising edges 1628 to 1652 ns, 0 and
    -- CR are sent with their pulses (CR read at 1692 ns).
    -- Expects: no request while CR is there without a pulse. Then E4 for
    -- R10 (request after 1700 ns): address x"10" has no register. 2 write
    -- pulses, 15 requests.
    -- Why: uart_rx gives its shift register as rx_data_o. While the next
    -- character comes in, rx_data_o shows other bytes without a pulse.
    -- One of them can be x"0D": after a 4, when a 0 comes in. So cmd_dec
    -- may look at rx_data_i only together with rx_valid_i. Both address
    -- digits count (C06): x"10" is not x"00".
    -- Finds: command_end_s without rx_valid_i; the address taken without
    -- char_new_s; only the last address digit taken; no check of the
    -- address, or a check only for a write; the digit flag of T6 not
    -- cleared.
    -- rising edge at 1612 ns, the 1 at 1615 ns
    send_text("R1");
    wait_edges(1); -- rising edge at 1620 ns, now 1621 ns
    WAIT FOR clk_period_c / 4; -- rising edge at 1620 ns, now 1623 ns
    char_byte_s <= x"0D";
    -- rising edges 1628 to 1652 ns, checks 1629 to 1653 ns
    check_edges(1 + margin_c, '0', '0', "1010", "T7: CR without a pulse");
    -- rising edge at 1684 ns, CR at 1687 ns
    send_text("0" & CR);
    wait_edges(2); -- rising edge at 1700 ns, now 1701 ns
    check_outputs('0', '1', "1010", "T7: R10");
    check_error(error_e4_tb_c, "T7: R10");
    send_ack; -- rising edge at 1700 ns, '1' at 1703 ns
    -- rising edge at 1708 ns, check at 1709 ns
    check_edges(1, '0', '0', "1010", "T7: after the acknowledge");
    check_count(2, 15, "T7");

    -- T8: address without a register, register that is read only
    -- Does: WFF05 and CR are sent, then W0005 and CR.
    -- Expects: E4 for WFF05 (request after 1820 ns), E6 for W0005 (request
    -- after 1932 ns). No write pulse, CTRL stays 1010. 2 write pulses, 17
    -- requests.
    -- Why: C05 and C06. x"FF" is the highest address. reg_file says for
    -- it "no register" and "not writable", so both checks fail: E4 is
    -- checked before E6. ID at x"00" is there, but it is read only. A
    -- write that is rejected gives no write pulse (R03).
    -- Finds: E4 and E6 swapped; no check of read only (W0005 gets a
    -- write pulse); a wrong code for E6; F not a digit.
    -- rising edge at 1804 ns, CR at 1807 ns
    send_text("WFF05" & CR);
    wait_edges(2); -- rising edge at 1820 ns, now 1821 ns
    check_outputs('0', '1', "1010", "T8: WFF05");
    check_error(error_e4_tb_c, "T8: WFF05");
    send_ack; -- rising edge at 1820 ns, '1' at 1823 ns
    -- rising edge at 1916 ns, CR at 1919 ns
    send_text("W0005" & CR);
    wait_edges(2); -- rising edge at 1932 ns, now 1933 ns
    check_outputs('0', '1', "1010", "T8: W0005");
    check_error(error_e6_tb_c, "T8: W0005");
    send_ack; -- rising edge at 1932 ns, '1' at 1935 ns
    -- rising edge at 1940 ns, check at 1941 ns
    check_edges(1, '0', '0', "1010", "T8: after the acknowledge");
    check_count(2, 17, "T8");

    -- T9: a command while a reply waits
    -- Does: W010F and CR are sent (CR read at 2044 ns). The reply gets no
    -- acknowledge yet. While it waits, w0105 and CR are sent (CR read at
    -- 2164 ns). Then the acknowledge comes (read at 2196 ns).
    -- Expects: write pulse with x"01" and x"0F", CTRL goes from 1010 to
    -- 1111, reply to a write, x"01", x"0F". After w0105, at the rising
    -- edges 2164 to 2188 ns: the request is still '1', the reply is the
    -- same, CTRL is still 1111. After the acknowledge, at the rising
    -- edges 2196 to 2220 ns: no request, CTRL still 1111. 3 write pulses,
    -- 18 requests.
    -- Why: a valid command after rejected ones is done (C07). The request
    -- stays until tx_seq takes the reply, and the reply must not change
    -- while it waits: tx_seq reads it in this time. A command that comes
    -- in this time is lost (V13, decision CD9). It is not done later
    -- either: w0105 would make CTRL 0101.
    -- Finds: characters taken in every state (reply_write_o goes to
    -- '0'); reply_st left without the acknowledge; the error code stored
    -- at every rising edge (it changes while the reply waits); the error
    -- code stored only when there is an error (the E6 of T8 stays).
    -- rising edge at 2036 ns, CR at 2039 ns
    send_text("W010F" & CR);
    wait_edges(2); -- rising edge at 2052 ns, now 2053 ns
    check_outputs('1', '0', "1010", "T9: write pulse");
    check_write(x"01", x"0F", "T9: write pulse");
    -- rising edge at 2060 ns, check at 2061 ns
    check_edges(1, '0', '1', "1111", "T9: reply");
    check_reply('1', x"01", x"0F", "T9: reply");
    -- rising edge at 2156 ns, CR at 2159 ns
    send_text("w0105" & CR);
    -- rising edges 2164 to 2188 ns, checks 2165 to 2189 ns
    check_edges(1 + margin_c, '0', '1', "1111", "T9: lost command");
    check_reply('1', x"01", x"0F", "T9: lost command"); -- still 2189 ns
    send_ack; -- rising edge at 2188 ns, '1' at 2191 ns
    -- rising edges 2196 to 2220 ns, checks 2197 to 2221 ns
    check_edges(1 + margin_c, '0', '0', "1111",
                "T9: after the acknowledge");
    check_count(3, 18, "T9");

    -- T10: empty line and LF
    -- Does: CR and CR are sent (read at 2244 and 2260 ns). Then LF, R0, LF,
    -- 1 and CR are sent (CR read at 2388 ns).
    -- Expects: no request at the rising edges 2260 to 2284 ns. Then one
    -- reply (request after 2396 ns): reply to a read, x"01", x"0F", no
    -- error. 3 write pulses, 19 requests.
    -- Why: a CR without a character in front of it is an empty line, it
    -- gets no reply. LF is no character of a command. A terminal that
    -- sends CR and LF gives the LF in front of the next command. An LF
    -- inside a command is ignored too.
    -- Finds: empty line not ignored (it gets a reply, E2); LF counted as
    -- a character; LF ends a command; a wrong code of LF in the package.
    -- rising edges at 2236 and 2252 ns, CR at 2239 and 2255 ns
    send_text(CR & CR);
    -- rising edges 2260 to 2284 ns, checks 2261 to 2285 ns
    check_edges(1 + margin_c, '0', '0', "1111", "T10: empty lines");
    -- rising edge at 2380 ns, CR at 2383 ns
    send_text(LF & "R0" & LF & "1" & CR);
    wait_edges(2); -- rising edge at 2396 ns, now 2397 ns
    check_outputs('0', '1', "1111", "T10: reply");
    check_reply('0', x"01", x"0F", "T10: reply");
    send_ack; -- rising edge at 2396 ns, '1' at 2399 ns
    -- rising edge at 2404 ns, check at 2405 ns
    check_edges(1, '0', '0', "1111", "T10: after the acknowledge");
    check_count(3, 19, "T10");

    -- T11: reset in a reply
    -- Does: RX1 and CR are sent (CR read at 2476 ns), X is no digit. The
    -- request comes after 2484 ns. Reset on at 2485 ns, off at 2487 ns: 2 ns,
    -- with no edge of the clock in between. Then R01 and CR are sent
    -- (CR read at 2556 ns).
    -- Expects: E2 before the reset. At 2486 ns, 1 ns after the reset came
    -- on: no request, CTRL 0000. Then the reply to R01 (request after
    -- 2564 ns): reply to a read, x"01", x"00", no error. 3 write pulses,
    -- 20 requests: the request of RX1 is not counted, it is never read
    -- at a rising edge.
    -- Why: the reset is asynchronous, so every flip-flop must take it
    -- without an edge of the clock. When it comes, the request is '1',
    -- the counter is still 3 and the digit flag is still '1': they are
    -- cleared only at the next rising edge in reply_st. If one of them
    -- is not reset, R01 gets E3 or E2.
    -- Finds: no reset branch, a synchronous reset or rst_i not in the
    -- sensitivity list, for state_p, char_count_p or digit_error_p; no
    -- digit check for the address digits.
    -- rising edge at 2468 ns, CR at 2471 ns
    send_text("RX1" & CR);
    wait_edges(2); -- rising edge at 2484 ns, now 2485 ns
    check_outputs('0', '1', "1111", "T11: before the reset");
    check_error(error_e2_tb_c, "T11: before the reset");
    rst_s <= '1'; -- rising edge at 2484 ns, still 2485 ns
    WAIT FOR settle_c; -- 2486 ns, no rising edge since the reset
    check_outputs('0', '0', "0000", "T11: reset not at once");
    WAIT FOR settle_c; -- 2487 ns, 1 ns before the falling edge
    rst_s <= '0';
    -- rising edge at 2548 ns, CR at 2551 ns
    send_text("R01" & CR);
    wait_edges(2); -- rising edge at 2564 ns, now 2565 ns
    check_outputs('0', '1', "0000", "T11: reply");
    check_reply('0', x"01", x"00", "T11: reply");
    send_ack; -- rising edge at 2564 ns, '1' at 2567 ns
    -- rising edge at 2572 ns, check at 2573 ns
    check_edges(1, '0', '0', "0000", "T11: after the acknowledge");
    check_count(3, 20, "T11");

    -- T12: value out of range
    -- Does: five commands are sent, each with CR: w010f, W0110, W0180,
    -- W01A9 and R01 (CR read at 2676, 2796, 2908, 3020 and 3100 ns).
    -- Expects: w010f is done: write pulse with x"01" and x"0F", CTRL
    -- goes from 0000 to 1111, reply to a write, x"01", x"0F". W0110,
    -- W0180 and W01A9 get E5 (requests after 2804, 2916 and 3028 ns),
    -- no write pulse, CTRL stays 1111. R01 gets the reply to a read,
    -- x"01", x"0F", no error (request after 3108 ns). 4 write pulses,
    -- 25 requests.
    -- Why: CTRL stores the bits 3 to 0. A write with one of the bits 7
    -- to 4 set is rejected (C04) and changes nothing (C05). x"0F" is
    -- the highest value that is allowed, x"10" the lowest that is not
    -- (V03). x"10" has only bit 4 set and x"80" only bit 7, the two ends
    -- of the checked bits. The low bits of x"A9" would make CTRL 1001.
    -- A valid command after E5 is done (C07). When R01 is checked, the
    -- value register still holds x"A9": the range counts only for a
    -- write. f is the last letter of a to f, A the first of A to F.
    -- Finds: no range check; the checked bits start at bit 5 (W0110 is
    -- written) or end at bit 6 (W0180 is written); the range also
    -- checked for a read; a wrong code for E5; A or f not a digit.
    -- rising edge at 2668 ns, CR at 2671 ns
    send_text("w010f" & CR);
    wait_edges(2); -- rising edge at 2684 ns, now 2685 ns
    check_outputs('1', '0', "0000", "T12: write pulse");
    check_write(x"01", x"0F", "T12: write pulse");
    -- rising edge at 2692 ns, check at 2693 ns
    check_edges(1, '0', '1', "1111", "T12: reply to w");
    check_reply('1', x"01", x"0F", "T12: reply to w");
    send_ack; -- rising edge at 2692 ns, '1' at 2695 ns
    -- rising edge at 2788 ns, CR at 2791 ns
    send_text("W0110" & CR);
    wait_edges(2); -- rising edge at 2804 ns, now 2805 ns
    check_outputs('0', '1', "1111", "T12: W0110");
    check_error(error_e5_tb_c, "T12: W0110");
    send_ack; -- rising edge at 2804 ns, '1' at 2807 ns
    -- rising edge at 2900 ns, CR at 2903 ns
    send_text("W0180" & CR);
    wait_edges(2); -- rising edge at 2916 ns, now 2917 ns
    check_outputs('0', '1', "1111", "T12: W0180");
    check_error(error_e5_tb_c, "T12: W0180");
    send_ack; -- rising edge at 2916 ns, '1' at 2919 ns
    -- rising edge at 3012 ns, CR at 3015 ns
    send_text("W01A9" & CR);
    wait_edges(2); -- rising edge at 3028 ns, now 3029 ns
    check_outputs('0', '1', "1111", "T12: W01A9");
    check_error(error_e5_tb_c, "T12: W01A9");
    send_ack; -- rising edge at 3028 ns, '1' at 3031 ns
    -- rising edge at 3092 ns, CR at 3095 ns
    send_text("R01" & CR);
    wait_edges(2); -- rising edge at 3108 ns, now 3109 ns
    check_outputs('0', '1', "1111", "T12: reply to R");
    check_reply('0', x"01", x"0F", "T12: reply to R");
    send_ack; -- rising edge at 3108 ns, '1' at 3111 ns
    -- rising edge at 3116 ns, check at 3117 ns
    check_edges(1, '0', '0', "1111", "T12: after the acknowledge");
    check_count(4, 25, "T12");

    -- T13: read only and out of range
    -- Does: W00A9 and CR are sent (CR read at 3220 ns).
    -- Expects: E6 (request after 3228 ns). No write pulse, CTRL stays
    -- 1111. 4 write pulses, 26 requests.
    -- Why: ID is read only and x"A9" is out of range, so two checks
    -- fail. The value is looked at only when the register is there and
    -- can be written: E6 is checked before E5.
    -- Finds: E5 and E6 swapped; the range checked before the address.
    -- rising edge at 3212 ns, CR at 3215 ns
    send_text("W00A9" & CR);
    wait_edges(2); -- rising edge at 3228 ns, now 3229 ns
    check_outputs('0', '1', "1111", "T13: W00A9");
    check_error(error_e6_tb_c, "T13: W00A9");
    send_ack; -- rising edge at 3228 ns, '1' at 3231 ns
    -- rising edge at 3236 ns, check at 3237 ns
    check_edges(1, '0', '0', "1111", "T13: after the acknowledge");
    check_count(4, 26, "T13");

    -- Result, still at 3237 ns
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

END tb_cmd_dec_a;