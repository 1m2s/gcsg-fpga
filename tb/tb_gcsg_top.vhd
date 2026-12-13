LIBRARY ieee;
  USE ieee.std_logic_1164.ALL; --std_logic
  USE ieee.numeric_std.ALL; -- to_unsigned thats need to turn a char into 8 bits
LIBRARY work;
  USE work.uart_p.ALL; --gives uart_width_c = 8
  USE work.gcsg_pkg.ALL; --gcsg_pkg gives the component gcsg_top_e and type uart_byte_t

ENTITY tb_gcsg_top_e IS --tb enitiy has no ports 
END tb_gcsg_top_e;

ARCHITECTURE tb_gcsg_top_a OF tb_gcsg_top_e IS
  CONSTANT clk_period_c : time := 8 ns; -- 1 cp for 125Mhz
  CONSTANT settle_c : time := 1 ns; --each check waits 1ns after a rising edge so outputrs have their new values
  CONSTANT bit_time_9600_tb_c : positive := 13021; --1 bit time at 9600 bayd in clock period the same as br_9600_c in uart_p
  CONSTANT frame_bits_tb_c : positive := 11; --the number of bit times 10frame and transmitter adds 1 idle bit time
  CONSTANT blocked_time_tb_c : positive := 150000; --how long one passage of the ball blocks the beam 150000x8ns=1.2ms
  --passgae ends at 1.2ms and debounce adds 1ms
  CONSTANT count_start_tb_c : positive := 300000; --wait from the start of the passage to the first command 300000x8ns=2.4ms 
  --number of extra rising edges checked after a pulse to make sure its really over 
  CONSTANT margin_c : positive := 3;

  SIGNAL clk_s : std_logic := '0'; 
  SIGNAL rst_s : std_logic := '1';
  SIGNAL sensor_s : std_logic := '0';
  SIGNAL pc_line_s : std_logic := '1'; --idle
  --they have no start value because the design drives them
  SIGNAL fpga_line_s : std_logic; --wire for tx_o
  SIGNAL test_pulse_s : std_logic; --wire for test_o
  SIGNAL error_pulse_s : std_logic; --wire for err_o

  --these count from 0ns and never cleared
  SIGNAL line_low_count_s : natural := 0; --counts rising edges where tx_o is '0'
  SIGNAL error_count_s : natural := 0; --counts rising edges where err_o is '1'

  SIGNAL sim_end_s : std_logic := '0'; --when this becomes 1 clock stops and the sim ends

BEGIN
  dut : gcsg_top_e --design under test
    PORT MAP(
      clk_i => clk_s,
      rst_i => rst_s,
      sensor_i => sensor_s,
      rx_i => pc_line_s,
      tx_o => fpga_line_s,
      test_o => test_pulse_s,
      err_o => error_pulse_s
    );

  clk_p : PROCESS
  BEGIN
    WHILE (sim_end_s = '0') LOOP --repeats as long as the simulation should run
      clk_s <= '0';
      WAIT FOR clk_period_c / 2; --4ns low
      clk_s <= '1';
      WAIT FOR clk_period_c / 2; --4ns high
    END LOOP;
    WAIT; --this wait is mandatory to hold the process and make sim end
  END PROCESS clk_p;

  count_p : PROCESS(clk_s)
  BEGIN
    IF (clk_s'event AND clk_s = '1') THEN --every rising edge
      --counts where the line to the pc is '0' , it catches a wrong bit in the places where no checks run
      IF (fpga_line_s = '0') THEN
        line_low_count_s <= line_low_count_s + 1;
      END IF;
      --counts edges were err_o is '1'
      IF (error_pulse_s = '1') THEN
        error_count_s <= error_count_s + 1;
      END IF;
    END IF;
  END PROCESS count_p;

  stim_p : PROCESS -- this process plays the pendulum and the pc 

    VARIABLE pass_v : integer := 0;
    VARIABLE fail_v : integer := 0;

    PROCEDURE check (ok_i : IN boolean; msg_i : IN string) IS
    BEGIN
      --if ok_i is false it prints msg_i , error prints but lets sim go on
      ASSERT ok_i REPORT msg_i SEVERITY error;
      --add 1 to the passed or failed counter
      IF ok_i THEN
        pass_v := pass_v + 1;
      ELSE
        fail_v := fail_v + 1;
      END IF;
    END PROCEDURE check;

    -- checks all 3 outputs right now with one check per pin, & joins two strings so the message names the pin
    PROCEDURE check_outputs (line_i : IN std_logic; test_i : IN std_logic;
      err_i : IN std_logic; msg_i : IN string) IS
    BEGIN
      check(fpga_line_s = line_i, msg_i & ": tx_o");
      check(test_pulse_s = test_i, msg_i & ": test_o");
      check(error_pulse_s = err_i, msg_i & ": err_o");
    END PROCEDURE check_outputs;

    --this does 3 checks after each n_i rising each 
    PROCEDURE check_edges (n_i : IN positive; line_i : IN std_logic;
      test_i : IN std_logic; err_i : IN std_logic; msg_i : IN string) IS
    BEGIN
      FOR i IN 1 TO n_i LOOP
        WAIT UNTIL clk_s = '1'; --wait for a rising each
        WAIT FOR settle_c; --wait 1ns 
        check_outputs(line_i, test_i, err_i, msg_i);
      END LOOP;
    END PROCEDURE check_edges;

    --compares the counters with the expected numbers , 2 checks 
    PROCEDURE check_count (line_count_i : IN natural;
      error_count_i : IN natural; msg_i : IN string) IS
    BEGIN
      check(line_low_count_s = line_count_i, msg_i & ": line low");
      check(error_count_s = error_count_i, msg_i & ": err_o high");
    END PROCEDURE check_count;

    --waits for n_i rising egdes plus 1ns with no check
    PROCEDURE wait_edges (n_i : IN positive) IS
    BEGIN
      FOR i IN 1 TO n_i LOOP
        WAIT UNTIL clk_s = '1';
      END LOOP;
      WAIT FOR settle_c;
    END PROCEDURE wait_edges;

    --this plays one passage of the ball and waits 2ns so the inputs changes
    --3ns after a rising edge and not on one then it sets the beam blocked '1' now
    --and free '0' 1.2ms later
    PROCEDURE send_passage IS
    BEGIN
      WAIT FOR clk_period_c / 4;
      sensor_s <= '1', '0' AFTER blocked_time_tb_c * clk_period_c;
    END PROCEDURE send_passage;

    --this plays the pc sending text, byte_v holds one char as 8 bits 
    PROCEDURE send_text (text_i : IN string; bit_time_i : IN positive) IS
      VARIABLE byte_v : uart_byte_t;
    BEGIN
      WAIT FOR clk_period_c / 4;
      -- goes through the characters one by one 
      FOR i IN text_i'range LOOP
        byte_v := std_logic_vector(
          --character'pos gives the number of the character in the ASCII table, for example 'W' gives 87, and this is turned into 8 bits.
          to_unsigned(character'pos(text_i(i)), uart_width_c));

        pc_line_s <= '0', --sends start bit
          byte_v(0) AFTER 1 * bit_time_i * clk_period_c,  --data bit 0 one bit later
          byte_v(1) AFTER 2 * bit_time_i * clk_period_c,
          byte_v(2) AFTER 3 * bit_time_i * clk_period_c,
          byte_v(3) AFTER 4 * bit_time_i * clk_period_c,
          byte_v(4) AFTER 5 * bit_time_i * clk_period_c,
          byte_v(5) AFTER 6 * bit_time_i * clk_period_c,
          byte_v(6) AFTER 7 * bit_time_i * clk_period_c,
          byte_v(7) AFTER 8 * bit_time_i * clk_period_c, --last data bit
          '1' AFTER 9 * bit_time_i * clk_period_c; --sends stop bit '1' and line stays 1 afterwards

        IF (i /= text_i'high) THEN --if this is not the last char, wait one whole char (10 bit time)
          WAIT FOR 10 * bit_time_i * clk_period_c;
        END IF;
      END LOOP;
    END PROCEDURE send_text;

    --this plays the pc receiving
    PROCEDURE take_text (text_i : IN string; bit_time_i : IN positive;
      msg_i : IN string) IS
      VARIABLE frame_v : std_logic_vector(uart_width_c + 1 DOWNTO 0); --holds 10 bits
      VARIABLE byte_v : uart_byte_t; --expected char
    BEGIN
      --goes to the middle of start bit and reads 
      FOR i IN text_i'range LOOP
        wait_edges(bit_time_i / 2);
        frame_v(0) := fpga_line_s;
        --it reads the 8 data bits and the stop bit in the middle of its bit time, one bit apart
        FOR bit_nr IN 1 TO uart_width_c + 1 LOOP
          wait_edges(bit_time_i);
          frame_v(bit_nr) := fpga_line_s;
        END LOOP;

        byte_v := std_logic_vector( 
          to_unsigned(character'pos(text_i(i)), uart_width_c)); --this is the expected chat as 8 bits
        -- checks the whole char stop bit 1 , data bit , stop bit 0 
        --integer'image(i) turns the number of the character into text for the message
        check(frame_v = '1' & byte_v & '0',
              msg_i & ": character " & integer'image(i) & ": tx_o");
        --between chars it goes from the middle of the stop bit to the next start bit
        --it ends in the middle of the last stop bit
        IF (i /= text_i'high) THEN
          wait_edges((frame_bits_tb_c - uart_width_c - 1) * bit_time_i
                     - bit_time_i / 2);
        END IF;
      END LOOP;
    END PROCEDURE take_text;

  BEGIN
    --T1:reset
    --at 3 rising edges while reset is on it checks line is 1 and no test pulse or error pulse
    check_edges(3, '1', '0', '0', "T1: during the reset"); 
    --release the reset after 3ns after a rising edge
    WAIT FOR clk_period_c / 4;
    rst_s <= '0';
    
    --T2: start after the RESET
    check_edges(2, '1', '0', '0', "T2: before the test pulse"); -- nothing may change because of the rst_sync 2 ff
    check_edges(1, '1', '1', '0', "T2: first test pulse"); --first test pulse marks edge where uart's reset ended
    check_edges(1 + margin_c, '1', '0', '0', "T2: after the test pulse"); --margin

    wait_edges(bit_time_9600_tb_c); --leave line idle for one bit time
    send_text("W3A5" & "R3", bit_time_9600_tb_c); -- write a5 into reg 3 then read reg 3
    wait_edges(130204); --waits until one rising edge before the reply's start bit
    check_edges(1, '1', '0', '0', "T3: before the reply"); --last edge before the start bit line is 1
    check_edges(1, '0', '0', '0', "T3: start bit");  -- start bit
    take_text("A5" & CR & LF, bit_time_9600_tb_c, "T3: reply"); --this reads and checks the four reply characters
    check_count(325525, 0, "T3"); --the line was low for 25 '0' in data + start bit  

    --T4:period of the DataPath
    wait_edges(bit_time_9600_tb_c); --idle bit time
    send_passage; --one passage
    wait_edges(count_start_tb_c); --wait 2.4ms datapath starts counting at 13085628 ns.
    send_text("R9", bit_time_9600_tb_c); --reads address 0x9 period byte 0
    wait_edges(136202); --wait is diffrent from t3 as transmitters baud counter runs freely since the reset
    --these check teh start bit and the reply 31 as the count was 00002231 at the moment and byte 0 is last 2 digits
    check_edges(1, '1', '0', '0', "T4: before byte 0");
    check_edges(1, '0', '0', '0', "T4: start bit of byte 0");
    take_text("31" & CR & LF, bit_time_9600_tb_c, "T4: byte 0");
    --all these blocks same process for address a and b and c 
    wait_edges(bit_time_9600_tb_c);
    send_text("RA", bit_time_9600_tb_c);
    wait_edges(136719);
    check_edges(1, '1', '0', '0', "T4: before byte 1");
    check_edges(1, '0', '0', '0', "T4: start bit of byte 1");
    take_text("88" & CR & LF, bit_time_9600_tb_c, "T4: byte 1");
    wait_edges(bit_time_9600_tb_c);
    send_text("RB", bit_time_9600_tb_c);
    wait_edges(136719);
    check_edges(1, '1', '0', '0', "T4: before byte 2");
    check_edges(1, '0', '0', '0', "T4: start bit of byte 2");
    take_text("01" & CR & LF, bit_time_9600_tb_c, "T4: byte 2");
    wait_edges(bit_time_9600_tb_c);
    send_text("RC", bit_time_9600_tb_c);
    wait_edges(136719);
    check_edges(1, '1', '0', '0', "T4: before byte 3");
    check_edges(1, '0', '0', '0', "T4: start bit of byte 3");
    take_text("00" & CR & LF, bit_time_9600_tb_c, "T4: byte 3");
    check_count(1653667, 0, "T4"); --still no pulse error

    --T5: forbidden write
    wait_edges(bit_time_9600_tb_c);
    send_text("W9", bit_time_9600_tb_c); --tries to write to address 9 which is read-only
    wait_edges(123704);
    check_edges(1, '1', '1', '0', "T5: before the error pulse"); --one edge earlier test_o is 1 it shows revicers byte valid pulse 
    --check the error plse lasting only one clock period and it staying 0 for 4 edges after it
    check_edges(1, '1', '0', '1', "T5: error pulse"); 
    check_edges(1 + margin_c, '1', '0', '0', "T5: after the error pulse");
    --after 2 quiet bit times the lines count is unchanged (no reply) and the error count is 1
    wait_edges(2 * bit_time_9600_tb_c);
    check_count(1653667, 1, "T5");

    --T6: reset in the middle of a reply
    --read reg 3 and stops after of the first edge of the reply's start bit
    send_text("R3", bit_time_9600_tb_c); 
    wait_edges(130198);
    check_edges(1, '1', '0', '0', "T6: before the reply");
    check_edges(1, '0', '0', '0', "T6: before the reset");
    --reset on , since reset is asynch uart takes it at once
    rst_s <= '1';
    WAIT FOR settle_c;
    check_outputs('1', '0', '0', "T6: reset at once"); 
    WAIT FOR settle_c;
    --release the button so press last only 2 ns before the next falling edge
    --the cut start bit is never counted because no rising edge read it 
    rst_s <= '0'; 
    --this reads r3 again it must be 7F the reset value no longer A5
    --that shows the register block was reset
    wait_edges(bit_time_9600_tb_c);
    send_text("R3", bit_time_9600_tb_c);
    wait_edges(130211);
    check_edges(1, '1', '0', '0', "T6: before the reset value");
    check_edges(1, '0', '0', '0', "T6: start bit of the reset value");
    take_text("7F" & CR & LF, bit_time_9600_tb_c, "T6: reset value"); 
    --this readds period byte 1 it must be 00 the datapath was reset to 0 and has no new passage to count
    wait_edges(bit_time_9600_tb_c);
    send_text("RA", bit_time_9600_tb_c);
    wait_edges(136719);
    check_edges(1, '1', '0', '0', "T6: before byte 1");
    check_edges(1, '0', '0', '0', "T6: start bit of byte 1");
    take_text("00" & CR & LF, bit_time_9600_tb_c, "T6: byte 1");
    --lines grows by 50 '0' bits of data and start bits , error count stays 1
    check_count(2304717, 1, "T6");

    --if nothing failed, it prints the success line with the number of checks
    IF (fail_v = 0) THEN
      REPORT "Everything is fine: " & integer'image(pass_v)
             & " checks passed" SEVERITY note; --note is only info
    ELSE --otherwise it prints how many of all checks failed
      REPORT integer'image(fail_v) & " of "
             & integer'image(pass_v + fail_v)
             & " checks failed" SEVERITY error;
    END IF;

    sim_end_s <= '1'; --stops the clock 
    WAIT; --sim ends at 57552885
  END PROCESS stim_p;
END tb_gcsg_top_a;
