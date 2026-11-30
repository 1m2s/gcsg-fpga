--! @file  cmd_dec_a.vhd
--! @brief  Architecture of the command decoder
--! @author  M.Sellami
--------------------------------------------------------------------------

--! @brief Moore FSM that controls the registers of a command and its checks
ARCHITECTURE cmd_dec_a OF cmd_dec_e IS

  --! @brief States of the FSM, the first one is the reset state
  TYPE cmd_dec_state_t IS (
    collect_st, --! takes the characters of a command until CR
    check_st, --! CR came, the error code of the checks is stored
    write_st, --! a write without error, the write pulse is given
    reply_st --! the reply waits until tx_seq has taken it
  );

  SIGNAL state_s : cmd_dec_state_t; --! state of the FSM
  SIGNAL nextstate_s : cmd_dec_state_t; --! state after the next rising edge
  SIGNAL char_take_s : std_logic; --! '1' lets the registers take a character
  SIGNAL error_store_s : std_logic; --! '1' loads the error code register
  SIGNAL reg_write_enable_s : std_logic; --! '1' in write_st
  SIGNAL reply_request_s : std_logic; --! '1' in reply_st
  SIGNAL command_clear_s : std_logic; --! '1' clears counter and digit flag
  SIGNAL char_new_s : std_logic; --! '1': a character of a command is taken
  SIGNAL command_end_s : std_logic; --! '1': CR is at the input
  SIGNAL hex_digit_ok_s : std_logic; --! '1': rx_data_i is a hexadecimal digit
  SIGNAL hex_digit_value_s : hex_digit_t; --! value of that digit
  --! characters of the command so far, the highest value means "too long"
  SIGNAL char_count_s : integer RANGE 0 TO command_length_max_c + 1;
  SIGNAL command_write_s : std_logic; --! '1': the command letter is W or w
  SIGNAL command_unknown_s : std_logic; --! '1': the letter is not W, w, R, r
  SIGNAL addr_s : reg_addr_t; --! address of the command
  SIGNAL write_data_s : reg_data_t; --! value of a write command
  SIGNAL digit_error_s : std_logic; --! '1': a character was not a digit
  --! number of characters that the command must have
  SIGNAL command_length_s : integer RANGE 0 TO command_length_max_c;
  SIGNAL check_error_s : error_code_t; --! error code of the checks, not stored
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
    nextstate_s <= state_s;
    CASE state_s IS
      WHEN collect_st =>
        -- CR ends a command, CR without a character is an empty line
        IF (command_end_s = '1' AND char_count_s /= 0) THEN
          nextstate_s <= check_st;
        END IF;
      WHEN check_st =>
        -- only a write without error goes to the register file
        IF (check_error_s = error_code_none_c AND command_write_s = '1') THEN
          nextstate_s <= write_st;
        ELSE
          nextstate_s <= reply_st;
        END IF;
      WHEN write_st =>
        -- one clock period
        nextstate_s <= reply_st;
      WHEN reply_st =>
        IF (reply_ack_i = '1') THEN
          nextstate_s <= collect_st;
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
      state_s <= nextstate_s;
    END IF;
  END PROCESS state_p;

  ------------------------------------------------------------------------
  -- FSM block 3: output logic
  ------------------------------------------------------------------------

  --! @brief Outputs of the FSM, they depend on the state only (Moore)
  output_p : PROCESS(state_s)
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
        reply_request_s <= '1';
        -- ready for the next command
        command_clear_s <= '1';
    END CASE;
  END PROCESS output_p;

  ------------------------------------------------------------------------
  -- Character at the input
  ------------------------------------------------------------------------

  -- CR and LF are not characters of a command
  char_new_s <= '1' WHEN (char_take_s = '1' AND rx_valid_i = '1' AND
    rx_data_i /= char_cr_c AND rx_data_i /= char_lf_c) ELSE '0';

  -- CR ends a command
  command_end_s <= '1' WHEN (rx_valid_i = '1' AND
    rx_data_i = char_cr_c) ELSE '0';

  ------------------------------------------------------------------------
  -- Hexadecimal digit
  ------------------------------------------------------------------------

  --! @brief Says if the character is a hexadecimal digit, and gives its value
  hex_digit_p : PROCESS(rx_data_i)
    --! the character as a number, for the comparisons and the addition
    VARIABLE rx_char_v : unsigned(uart_data_bits_c - 1 DOWNTO 0);
  BEGIN
    rx_char_v := unsigned(rx_data_i);
    -- defaults: the character is not a hexadecimal digit
    hex_digit_ok_s <= '0';
    hex_digit_value_s <= (OTHERS => '0');
    IF (rx_char_v >= unsigned(char_0_c) AND
        rx_char_v <= unsigned(char_9_c)) THEN
      -- 0 to 9 are x"30" to x"39", the low bits are the value
      hex_digit_ok_s <= '1';
      hex_digit_value_s <= std_logic_vector(
        rx_char_v(hex_digit_width_c - 1 DOWNTO 0));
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
        char_count_s <= 0;
      ELSIF (char_new_s = '1' AND char_count_s <= command_length_max_c) THEN
        char_count_s <= char_count_s + 1;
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
      IF (char_new_s = '1' AND char_count_s = 0) THEN
        IF (rx_data_i = char_upper_w_c OR rx_data_i = char_lower_w_c) THEN
          command_write_s <= '1';
          command_unknown_s <= '0';
        ELSIF (rx_data_i = char_upper_r_c OR rx_data_i = char_lower_r_c) THEN
          command_write_s <= '0';
          command_unknown_s <= '0';
        ELSE
          command_write_s <= '0';
          command_unknown_s <= '1';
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
      IF (char_new_s = '1' AND char_count_s /= 0 AND
          char_count_s <= command_addr_digits_c) THEN
        -- shift left by one digit, the new digit comes in from the right
        addr_s <=
          addr_s(reg_addr_width_c - hex_digit_width_c - 1 DOWNTO 0) &
          hex_digit_value_s;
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
    command_length_s, command_write_s, reg_addr_ok_i, reg_writable_i)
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