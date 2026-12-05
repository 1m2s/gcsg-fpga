--! @file  cmd_dec_a.vhd
--! @brief  Architecture of the command decoder
--! @author  M.Sellami
--------------------------------------------------------------------------

--! @brief Moore FSM that controls the registers of a command and its checks
--!
--! @dot
--! digraph cmd_dec_fsm {
--!   rankdir=LR;
--!   node [shape=circle, fontname="Helvetica", fontsize=10];
--!   edge [fontname="Helvetica", fontsize=9];
--!   rst [shape=point, style=invis];
--!   collect_st [shape=doublecircle,
--!               label="collect_st\nchar_take_s = '1'"];
--!   check_st [label="check_st\nerror_store_s = '1'"];
--!   write_st [label="write_st\nreg_write_enable_s = '1'"];
--!   reply_st [label="reply_st\nreply_request_s = '1'\n" +
--!                   "command_clear_s = '1'"];
--!   rst -> collect_st [label="rst_i"];
--!   collect_st -> check_st
--!     [label="command_end_s = '1' and\nchar_count_s /= 0"];
--!   check_st -> write_st
--!     [label="check_error_s = error_code_none_c\nand command_write_s = '1'"];
--!   check_st -> reply_st
--!     [label="check_error_s /= error_code_none_c\nor command_write_s /= '1'"];
--!   write_st -> reply_st [label="always"];
--!   reply_st -> collect_st [label="reply_ack_i = '1'"];
--! }
--! @enddot
ARCHITECTURE cmd_dec_a OF cmd_dec_e IS

  --! @brief States of the FSM, the first one is the reset state
  TYPE cmd_dec_state_t IS (
    collect_st, -- takes the characters of a command until CR
    check_st, -- CR came, the error code of the checks is stored
    write_st, -- a write without error, the write pulse is given
    reply_st -- the reply waits until tx_seq has taken it
  );
  --the state now (2FF)
  SIGNAL state_s : cmd_dec_state_t; --! state of the FSM
  SIGNAL nextstate_s : cmd_dec_state_t; --! state after the next rising edge
  --characters may be put away(1 in collect_st)
  SIGNAL char_take_s : std_logic; --! '1' lets the registers take a character
  --store the results of the checks (1 in check_st)
  SIGNAL error_store_s : std_logic; --! '1' loads the error code register
  --the write pulse 1 in write_st
  SIGNAL reg_write_enable_s : std_logic; --! '1' in write_st
  -- a reply waits 1 in reply_st
  SIGNAL reply_request_s : std_logic; --! '1' in reply_st
  --set the counter and the digit flag back to 0 (1 in reply_st)
  SIGNAL command_clear_s : std_logic; --! '1' clears counter and digit flag
  --1 for one clock period a character of a command is here and may be taken not CR or LF
  SIGNAL char_new_s : std_logic; --! '1': a character of a command is taken
  --1 for one clock period: for the character CR
  SIGNAL command_end_s : std_logic; --! '1': CR is at the input
  --1 when rx_data_i is 0 to 9 or A to F or a to f
  SIGNAL hex_digit_ok_s : std_logic; --! '1': rx_data_i is a hexadecimal digit
  --the value of that digit, 4 bits
  SIGNAL hex_digit_value_s : hex_digit_t; --! value of that digit
  --
  --! characters of the command so far, the highest value means "too long"
  --from 0 to 6 , 6 is not accetable as max is write 5 digits (3bits)
  SIGNAL char_count_s : integer RANGE 0 TO command_length_max_c + 1;
  -- 1 if the first character was W or w (1bit)
  SIGNAL command_write_s : std_logic; --! '1': the command letter is W or w
  -- 1 if the first character wasnt W , w , R , r (1bit)
  SIGNAL command_unknown_s : std_logic; --! '1': the letter is not W, w, R, r
  -- the address (8bits)
  SIGNAL addr_s : reg_addr_t; --! address of the command
  --the value (8bits)
  SIGNAL write_data_s : reg_data_t; --! value of a write command
  --1 means a character after the letter was not a hexadecimal digit (1bit)
  SIGNAL digit_error_s : std_logic; --! '1': a character was not a digit
  --
  --! number of characters that the command must have
  -- 5 for a write else 3 its an integer its not a counter and has no flipflop
  SIGNAL command_length_s : integer RANGE 0 TO command_length_max_c;
  --the result of the five checks at this moment
  SIGNAL check_error_s : error_code_t; --! error code of the checks, not stored
  -- the error code kept for the reply (3bits)
  SIGNAL error_code_s : error_code_t; --! error code of the last command

BEGIN

  ------------------------------------------------------------------------
  -- FSM block 1: next state logic
  ------------------------------------------------------------------------

  --! @brief Next state from the state, CR, the checks and the acknowledge
  nextstate_p : PROCESS(state_s, command_end_s, char_count_s, check_error_s,
    command_write_s, reply_ack_i)
  BEGIN
    -- no condition met: stay in the state
    nextstate_s <= state_s; --the default, because of this nexstate has a value on each path so no latch made
    CASE state_s IS
      WHEN collect_st =>
        -- CR ends a command, CR without a character is an empty line
        IF (command_end_s = '1' AND char_count_s /= 0) THEN --to check for empty lines if empty line stay in collect
          nextstate_s <= check_st; --if not a empty line go to check state
        END IF;
      WHEN check_st => -- this state always lasts one cp
        -- only a write without error goes to the register file
        --error code none is 000
        IF (check_error_s = error_code_none_c AND command_write_s = '1') THEN
          nextstate_s <= write_st;
        ELSE
          nextstate_s <= reply_st; --for error or read command
        END IF;
      WHEN write_st =>
        -- no condition so lasts one clock period , thats the length of the write pulse
        nextstate_s <= reply_st;
      WHEN reply_st =>
        IF (reply_ack_i = '1') THEN -- wait in reply_st until tx_seq gives the ack pulse
          nextstate_s <= collect_st; -- after ack pulse go to collect_st and start again
        END IF;
    END CASE;
  END PROCESS nextstate_p;

  ------------------------------------------------------------------------
  -- FSM block 2: state register
  ------------------------------------------------------------------------

  --! @brief Clocks the state
  state_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      state_s <= collect_st;
    ELSIF (clk_i'event AND clk_i = '1') THEN
      state_s <= nextstate_s; --at every rising edge the state takes the value of nextstate
    END IF;
  END PROCESS state_p;

  ------------------------------------------------------------------------
  -- FSM block 3: output logic
  ------------------------------------------------------------------------

  --! @brief Outputs of the FSM, they depend on the state only (Moore)
  output_p : PROCESS(state_s) --only state_s in sentivity list because its moore
  BEGIN
    -- defaults: no character is taken, nothing is stored, written or asked
    char_take_s <= '0';
    error_store_s <= '0';
    reg_write_enable_s <= '0';
    reply_request_s <= '0';
    command_clear_s <= '0';
    CASE state_s IS
      WHEN collect_st =>
        char_take_s <= '1';
      WHEN check_st =>
        error_store_s <= '1';
      WHEN write_st =>
        reg_write_enable_s <= '1';
      WHEN reply_st =>
        reply_request_s <= '1'; --request to tx_seq
        command_clear_s <= '1'; -- ready for the next command
    END CASE;
  END PROCESS output_p;

  ------------------------------------------------------------------------
  -- Character at the input
  ------------------------------------------------------------------------
  
  --a conditional signal assignment outside a process 
  -- char_new_s is 1 only if 4 things hold 
  -- 1)FSM is in collect_st, a character is new , its not CR(x"0D") , its not LF(x"0A")
  -- because rx_valid_i is a pulse so char_new_S is a pulse too 
  -- CR and LF are not characters of a command
  char_new_s <= '1' WHEN (char_take_s = '1' AND rx_valid_i = '1' AND
    rx_data_i /= char_cr_c AND rx_data_i /= char_lf_c) ELSE '0';

  -- CR ends a command 
  -- 1 for a clockperiod when the new char is CR only the FSM reads it and only in collect_st
  command_end_s <= '1' WHEN (rx_valid_i = '1' AND
    rx_data_i = char_cr_c) ELSE '0';

  ------------------------------------------------------------------------
  -- Hexadecimal digit
  ------------------------------------------------------------------------

  --! @brief Says if the character is a hexadecimal digit, and gives its value
  hex_digit_p : PROCESS(rx_data_i)
    --! the character as a number, for the comparisons and the addition
    VARIABLE rx_char_v : unsigned(uart_data_bits_c - 1 DOWNTO 0);
    --unsigned is a vector that vhdl treats as a number so >=,<=,+ work on ot
  BEGIN
    rx_char_v := unsigned(rx_data_i); -- keeps the same 8 bits but it only changes the type
    -- defaults: the character is not a hexadecimal digit , so no digit doesnt give a latch
    hex_digit_ok_s <= '0';
    hex_digit_value_s <= (OTHERS => '0');
    IF (rx_char_v >= unsigned(char_0_c) AND
        rx_char_v <= unsigned(char_9_c)) THEN
      -- 0 to 9 are x"30" to x"39", the low bits are the value
      hex_digit_ok_s <= '1'; --its a digit signal
      hex_digit_value_s <= std_logic_vector(
        rx_char_v(hex_digit_width_c - 1 DOWNTO 0)); --bit 3 down to 0 (lower 4 bits)
    ELSIF ((rx_char_v >= unsigned(char_upper_a_c) AND
            rx_char_v <= unsigned(char_upper_f_c)) OR
           (rx_char_v >= unsigned(char_lower_a_c) AND
            rx_char_v <= unsigned(char_lower_f_c))) THEN
      -- A is x"41" and a is x"61", the low bits are 1 and the value is 10
      hex_digit_ok_s <= '1'; 
      hex_digit_value_s <= std_logic_vector(
        rx_char_v(hex_digit_width_c - 1 DOWNTO 0) + hex_letter_offset_c);
    END IF;
  END PROCESS hex_digit_p;

  ------------------------------------------------------------------------
  -- Character counter
  ------------------------------------------------------------------------

  --! @brief Counts the characters of the command, it stops at "too long"
  char_count_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      char_count_s <= 0;
    ELSIF (clk_i'event AND clk_i = '1') THEN
      IF (command_clear_s = '1') THEN
        char_count_s <= 0; --in reply_st the counter goes back to 0
      ELSIF (char_new_s = '1' AND char_count_s <= command_length_max_c) THEN
        char_count_s <= char_count_s + 1; 
        --each new char adds a 1 as long as the counter is 5 or less
        --so it can reach 6 and then stop which is error E3
      END IF;
    END IF;
  END PROCESS char_count_p;

  ------------------------------------------------------------------------
  -- Command letter
  ------------------------------------------------------------------------

  --! @brief Keeps what the first character of the command says
  command_letter_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      command_write_s <= '0';
      command_unknown_s <= '0';
    ELSIF (clk_i'event AND clk_i = '1') THEN
      -- only the first character of a command gets in here because the counter is still 0
      IF (char_new_s = '1' AND char_count_s = 0) THEN 
        IF (rx_data_i = char_upper_w_c OR rx_data_i = char_lower_w_c) THEN
          command_write_s <= '1'; -- write case
          command_unknown_s <= '0';
        ELSIF (rx_data_i = char_upper_r_c OR rx_data_i = char_lower_r_c) THEN
          command_write_s <= '0'; --read case
          command_unknown_s <= '0';
        ELSE
          command_write_s <= '0';
          command_unknown_s <= '1'; --else unknown if not w or r
        END IF;
      END IF;
    END IF;
  END PROCESS command_letter_p;

  ------------------------------------------------------------------------
  -- Address register
  ------------------------------------------------------------------------

  --! @brief Takes the two address digits, they follow the command letter
  addr_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      addr_s <= (OTHERS => '0');
    ELSIF (clk_i'event AND clk_i = '1') THEN
      -- command_addr_digits_c is 2 so this is true when the counter is 1 or 2
      -- the two characters after the letter
      IF (char_new_s = '1' AND char_count_s /= 0 AND
          char_count_s <= command_addr_digits_c) THEN
        -- shift left by one digit, the new digit comes in from the right
        addr_s <=
          addr_s(reg_addr_width_c - hex_digit_width_c - 1 DOWNTO 0) &
          hex_digit_value_s; --joins the 2 digits (8-4-1=3 down to 0) so the old low half because the new high half 
          --and the new digit becomes the low half
      END IF;
    END IF;
  END PROCESS addr_p;

  ------------------------------------------------------------------------
  -- Value register
  ------------------------------------------------------------------------

  --! @brief Takes the digits after the address, the value of a write
  write_data_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      write_data_s <= (OTHERS => '0');
    ELSIF (clk_i'event AND clk_i = '1') THEN
      -- the same shift of value as in address register 
      --but it only starts when the counter is above 2 so char 4 and 5
      -- a 6th or 7th char is shiftned in too, but later gets a error and is never written
      IF (char_new_s = '1' AND char_count_s > command_addr_digits_c) THEN
        -- a digit too much is also taken, that command gets an error
        write_data_s <=
          write_data_s(reg_width_c - hex_digit_width_c - 1 DOWNTO 0) &
          hex_digit_value_s;
      END IF;
    END IF;
  END PROCESS write_data_p;

  ------------------------------------------------------------------------
  -- Digit error flag
  ------------------------------------------------------------------------

  --! @brief Set by a character after the letter that is no hexadecimal digit
  digit_error_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      digit_error_s <= '0';
    ELSIF (clk_i'event AND clk_i = '1') THEN
      IF (command_clear_s = '1') THEN
        digit_error_s <= '0';
      ELSIF (char_new_s = '1' AND char_count_s /= 0 AND
             hex_digit_ok_s = '0') THEN
        -- the flag is set when a char after the letter is not a not a hexadecimal digit
        -- it has no branch that sets it back by itself 
        -- so one wrong char is remebered until the clear in reply_st
        digit_error_s <= '1';
      END IF;
    END IF;
  END PROCESS digit_error_p;

  ------------------------------------------------------------------------
  -- Checks
  ------------------------------------------------------------------------

  -- a write has two characters more than a read, the value
  command_length_s <= command_length_write_c WHEN (command_write_s = '1')
    ELSE command_length_read_c;

  --! @brief The checks in the order of the specification, the first error wins
  check_p : PROCESS(char_count_s, command_unknown_s, digit_error_s,
    command_length_s, command_write_s, reg_addr_ok_i, reg_writable_i,
    write_data_s)
  BEGIN
    -- default: no error
    check_error_s <= error_code_none_c;
    IF (char_count_s > command_length_max_c) THEN
      check_error_s <= error_code_too_long_c;
    ELSIF (command_unknown_s = '1') THEN
      check_error_s <= error_code_unknown_c;
    ELSIF (digit_error_s = '1' OR char_count_s /= command_length_s) THEN
      check_error_s <= error_code_syntax_c;
    ELSIF (reg_addr_ok_i = '0') THEN
      check_error_s <= error_code_address_c;
    ELSIF (command_write_s = '1' AND reg_writable_i = '0') THEN
      check_error_s <= error_code_read_only_c;
    ELSIF (command_write_s = '1' AND unsigned(
           write_data_s(reg_width_c - 1 DOWNTO ctrl_bit_count_c)) /= 0) THEN
      check_error_s <= error_code_range_c;
    END IF;
  END PROCESS check_p;

  ------------------------------------------------------------------------
  -- Error code register
  ------------------------------------------------------------------------

  --! @brief Keeps the error code of the checks for the reply
  error_code_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      error_code_s <= error_code_none_c;
    ELSIF (clk_i'event AND clk_i = '1') THEN
      IF (error_store_s = '1') THEN
        error_code_s <= check_error_s;
      END IF;
    END IF;
  END PROCESS error_code_p;

  ------------------------------------------------------------------------
  -- output processing
  ------------------------------------------------------------------------

  reg_addr_o <= addr_s;
  reg_write_data_o <= write_data_s;
  reg_write_enable_o <= reg_write_enable_s;
  reply_request_o <= reply_request_s;
  reply_write_o <= command_write_s;
  reply_addr_o <= addr_s;
  -- the reply gives the value that the register holds, also after a write
  reply_data_o <= reg_read_data_i;
  reply_error_o <= error_code_s;

END cmd_dec_a;
