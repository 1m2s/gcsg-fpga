--! @file  tx_seq_a.vhd
--! @brief  Architecture of the TX sequencer
--! @author  M.Sellami
--------------------------------------------------------------------------

--! @brief Moore FSM that controls two flags, a message register and a counter
--!
--! @dot
--! digraph tx_seq_fsm {
--!   rankdir=LR;
--!   node [shape=circle, fontname="Helvetica", fontsize=10];
--!   edge [fontname="Helvetica", fontsize=9];
--!   rst [shape=point, style=invis];
--!   idle_st [shape=doublecircle,
--!            label="idle_st\nmessage_load_s = '1'"];
--!   start_st [label="start_st\ntx_start_s = '1'"];
--!   wait_st [label="wait_st"];
--!   ack_st [label="ack_st\nreply_ack_s = '1'"];
--!   rst -> idle_st [label="rst_i"];
--!   idle_st -> start_st [label="message_choice_s /= no_message"];
--!   start_st -> wait_st [label="always"];
--!   wait_st -> start_st
--!     [label="tx_done_i = '1' and\nchar_count_s /= message_length_s"];
--!   wait_st -> ack_st
--!     [label="tx_done_i = '1' and\nchar_count_s = message_length_s\n" +
--!            "and message_s = reply_message"];
--!   wait_st -> idle_st
--!     [label="tx_done_i = '1' and\nchar_count_s = message_length_s\n" +
--!            "and message_s /= reply_message"];
--!   ack_st -> idle_st [label="always"];
--! }
--! @enddot
ARCHITECTURE tx_seq_a OF tx_seq_e IS

  --! @brief States of the FSM, the first one is the reset state
  TYPE tx_seq_state_t IS (
    idle_st, -- no message runs, the next message is chosen
    start_st, -- one character is given to the transmitter
    wait_st, -- the transmitter sends that character
    ack_st -- a reply is sent, cmd_dec gets the acknowledge
  );

  --! The messages, the first one means that nothing waits
  TYPE message_t IS (
    no_message, -- nothing waits
    period_message, -- P and the 7 digits of the period
    timeout_message, -- T
    reply_message -- the reply to a command: W, R or E
  );

  SIGNAL state_s : tx_seq_state_t; --! state of the FSM
  SIGNAL nextstate_s : tx_seq_state_t; --! state after the next rising edge
  SIGNAL message_load_s : std_logic; --! '1' copies the choice into the register
  SIGNAL tx_start_s : std_logic; --! '1' in start_st
  SIGNAL reply_ack_s : std_logic; --! '1' in ack_st
  SIGNAL period_pending_s : std_logic; --! '1': a new period waits
  SIGNAL timeout_pending_s : std_logic; --! '1': a timeout waits
  SIGNAL message_choice_s : message_t; --! message that is taken next
  SIGNAL message_s : message_t; --! message that is sent now
  --
  --! characters of the message that the transmitter has got so far
  SIGNAL char_count_s : integer RANGE 0 TO message_length_max_c;
  SIGNAL message_letter_s : uart_byte_t; --! first character of the message
  --
  --! digits of the message in the form of a period, digit 0 in bits 3 to 0
  SIGNAL message_digits_s : period_t;
  --! number of digits of the message
  SIGNAL message_digit_count_s : integer RANGE 0 TO bcd_digit_count_c;
  --! number of characters of the message
  SIGNAL message_length_s : integer RANGE 0 TO message_length_max_c;
  SIGNAL digit_s : hex_digit_t; --! digit at the place of the counter
  SIGNAL tx_data_s : uart_byte_t; --! character at the place of the counter

BEGIN

  ------------------------------------------------------------------------
  -- FSM block 1: next state logic
  ------------------------------------------------------------------------

  --! @brief Next state from the state, the choice, the pulse and the counter
  nextstate_p : PROCESS(state_s, message_choice_s, tx_done_i, char_count_s,
    message_length_s, message_s)
  BEGIN
    -- no condition met: stay in the state
    nextstate_s <= state_s;
    CASE state_s IS
      WHEN idle_st =>
        -- a reply, a timeout or a period waits
        IF (message_choice_s /= no_message) THEN
          nextstate_s <= start_st;
        END IF;
      WHEN start_st =>
        -- one clock period
        nextstate_s <= wait_st;
      WHEN wait_st =>
        -- the pulse says that the transmitter is free again
        IF (tx_done_i = '1') THEN
          IF (char_count_s /= message_length_s) THEN
            -- the message has more characters
            nextstate_s <= start_st;
          ELSIF (message_s = reply_message) THEN
            nextstate_s <= ack_st;
          ELSE
            nextstate_s <= idle_st;
          END IF;
        END IF;
      WHEN ack_st =>
        -- one clock period
        nextstate_s <= idle_st;
    END CASE;
  END PROCESS nextstate_p;

  ------------------------------------------------------------------------
  -- FSM block 2: state register
  ------------------------------------------------------------------------

  --! @brief Clocks the state
  state_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      state_s <= idle_st;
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
    -- defaults: no message is taken, no start pulse, no acknowledge
    message_load_s <= '0';
    tx_start_s <= '0';
    reply_ack_s <= '0';
    CASE state_s IS
      WHEN idle_st =>
        message_load_s <= '1';
      WHEN start_st =>
        tx_start_s <= '1';
      WHEN wait_st =>
        NULL;
      WHEN ack_st =>
        reply_ack_s <= '1';
    END CASE;
  END PROCESS output_p;

  ------------------------------------------------------------------------
  -- Period flag
  ------------------------------------------------------------------------

  --! @brief Keeps the pulse of a new period until its message is taken
  period_pending_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      period_pending_s <= '0';
    ELSIF (clk_i'event AND clk_i = '1') THEN
      IF (per_valid_i = '1') THEN
        -- asked first, so a new pulse wins over the clear
        period_pending_s <= '1';
      ELSIF (message_load_s = '1' AND
             message_choice_s = period_message) THEN
        -- the message P is taken at this rising edge
        period_pending_s <= '0';
      END IF;
    END IF;
  END PROCESS period_pending_p;

  ------------------------------------------------------------------------
  -- Timeout flag
  ------------------------------------------------------------------------

  --! @brief Keeps the pulse of a timeout until its message is taken
  timeout_pending_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      timeout_pending_s <= '0';
    ELSIF (clk_i'event AND clk_i = '1') THEN
      IF (timeout_i = '1') THEN
        timeout_pending_s <= '1';
      ELSIF (message_load_s = '1' AND
             message_choice_s = timeout_message) THEN
        -- the message T is taken at this rising edge
        timeout_pending_s <= '0';
      END IF;
    END IF;
  END PROCESS timeout_pending_p;

  ------------------------------------------------------------------------
  -- Choice of the next message
  ------------------------------------------------------------------------

  --! @brief Chooses the next message in the order reply, timeout, period
  message_choice_p : PROCESS(reply_request_i, timeout_pending_s,
    period_pending_s)
  BEGIN
    -- default: nothing waits
    message_choice_s <= no_message;
    IF (reply_request_i = '1') THEN
      message_choice_s <= reply_message;
    ELSIF (timeout_pending_s = '1') THEN
      message_choice_s <= timeout_message;
    ELSIF (period_pending_s = '1') THEN
      message_choice_s <= period_message;
    END IF;
  END PROCESS message_choice_p;

  ------------------------------------------------------------------------
  -- Message register
  ------------------------------------------------------------------------

  --! @brief Keeps the message that is sent, a new event does not change it
  message_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      message_s <= no_message;
    ELSIF (clk_i'event AND clk_i = '1') THEN
      IF (message_load_s = '1') THEN
        -- idle: the register follows the choice
        message_s <= message_choice_s;
      END IF;
    END IF;
  END PROCESS message_p;

  ------------------------------------------------------------------------
  -- Character counter
  ------------------------------------------------------------------------

  --! @brief Counts the characters that the transmitter has got
  char_count_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      char_count_s <= 0;
    ELSIF (clk_i'event AND clk_i = '1') THEN
      IF (message_load_s = '1') THEN
        -- no message runs, the counter is held at 0
        char_count_s <= 0;
      ELSIF (tx_start_s = '1') THEN
        -- the transmitter takes the character at this rising edge
        char_count_s <= char_count_s + 1;
      END IF;
    END IF;
  END PROCESS char_count_p;

  ------------------------------------------------------------------------
  -- Form of the message
  ------------------------------------------------------------------------

  --! @brief Letter, digits and number of digits of the message
  message_form_p : PROCESS(message_s, period_i, reply_write_i, reply_addr_i,
    reply_data_i, reply_error_i)
  BEGIN
    -- defaults: no letter, no digit, every bit of the digits is '0'
    message_letter_s <= (OTHERS => '0');
    message_digits_s <= (OTHERS => '0');
    message_digit_count_s <= 0;
    CASE message_s IS
      WHEN no_message =>
        NULL;
      WHEN period_message =>
        message_letter_s <= char_upper_p_c;
        message_digits_s <= period_i;
        message_digit_count_s <= bcd_digit_count_c;
      WHEN timeout_message =>
        message_letter_s <= char_upper_t_c;
      WHEN reply_message =>
        IF (reply_error_i /= error_code_none_c) THEN
          -- the error code is the only digit
          message_letter_s <= char_upper_e_c;
          message_digits_s(error_code_width_c - 1 DOWNTO 0) <=
            reply_error_i;
          message_digit_count_s <= error_digit_count_c;
        ELSE
          IF (reply_write_i = '1') THEN
            message_letter_s <= char_upper_w_c;
          ELSE
            message_letter_s <= char_upper_r_c;
          END IF;
          -- two digits of the address, then two digits of the value
          message_digits_s(reg_addr_width_c + reg_width_c - 1 DOWNTO 0) <=
            reply_addr_i & reply_data_i;
          message_digit_count_s <= reply_digit_count_c;
        END IF;
    END CASE;
  END PROCESS message_form_p;

  -- the letter, CR and LF are added to the digits
  message_length_s <= message_digit_count_s + message_frame_chars_c;

  ------------------------------------------------------------------------
  -- Digit at the place of the counter
  ------------------------------------------------------------------------

  --! @brief Takes one digit out of the digits, the highest digit comes first
  digit_select_p : PROCESS(char_count_s, message_digit_count_s,
    message_digits_s)
  BEGIN
    -- default: no digit stands at this place
    digit_s <= (OTHERS => '0');
    FOR digit_nr IN 0 TO bcd_digit_count_c - 1 LOOP
      -- digit 0 is the last digit, digit 1 stands one place before it
      IF (char_count_s = message_digit_count_s - digit_nr) THEN
        digit_s <= message_digits_s(
          bcd_digit_width_c * digit_nr + bcd_digit_width_c - 1
          DOWNTO bcd_digit_width_c * digit_nr
        );
      END IF;
    END LOOP;
  END PROCESS digit_select_p;

  ------------------------------------------------------------------------
  -- Character for the transmitter
  ------------------------------------------------------------------------

  --! @brief The character at the place of the counter: letter, digit, CR, LF
  tx_data_p : PROCESS(char_count_s, message_digit_count_s, message_letter_s,
    digit_s)
    --! the digit as a number, for the comparison and the subtraction
    VARIABLE digit_v : unsigned(hex_digit_width_c - 1 DOWNTO 0);
  BEGIN
    digit_v := unsigned(digit_s);
    IF (char_count_s = 0) THEN
      tx_data_s <= message_letter_s;
    ELSIF (char_count_s <= message_digit_count_s) THEN
      IF (digit_v <= bcd_digit_max_c) THEN
        -- 0 to 9 are x"30" to x"39", the value is the low bits
        tx_data_s <=
          char_0_c(uart_data_bits_c - 1 DOWNTO hex_digit_width_c) &
          std_logic_vector(digit_v);
      ELSE
        -- A is x"41", the value 10 has the low bits 1
        tx_data_s <=
          char_upper_a_c(uart_data_bits_c - 1 DOWNTO hex_digit_width_c) &
          std_logic_vector(digit_v - hex_letter_offset_c);
      END IF;
    ELSIF (char_count_s = message_digit_count_s + 1) THEN
      tx_data_s <= char_cr_c;
    ELSE
      tx_data_s <= char_lf_c;
    END IF;
  END PROCESS tx_data_p;

  ------------------------------------------------------------------------
  -- output processing
  ------------------------------------------------------------------------

  reply_ack_o <= reply_ack_s;
  tx_data_o <= tx_data_s;
  tx_start_o <= tx_start_s;

END tx_seq_a;