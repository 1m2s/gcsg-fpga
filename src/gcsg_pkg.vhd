LIBRARY ieee;
  USE ieee.std_logic_1164.ALL; -- to get std_logic and std_logic_vector
  
LIBRARY work;
  USE work.uart_p.ALL; --to get uart_width_c from princejots package which is the data bits sent
  USE work.regpkg_p.ALL;  --to get ro_array_t and rw_array_t from sayujs package 

PACKAGE gcsg_pkg IS -- start of the package

  --constants

  --bcd counter with each decimal digit 0 to 9 stored in its own 4 bits
  CONSTANT bcd_digit_count_c : positive := 8; --number of bcd digits in the period
  CONSTANT bcd_digit_width_c : positive := 4; --the bits of one digit(4)

  --width of one period 8x4 = 32 bits 
  --matching datapath top period_o(31 downto 0) with largest value 9999 9999us = 100s
  CONSTANT per_width_c : positive := bcd_digit_count_c * bcd_digit_width_c; --width of one period 
  
  --width of one register: 8 bits 
  --note sayuj writes std_logic_vector(7 downto 0) no constant so i made my own 
  CONSTANT register_width_c : positive := 8;

  --types

  SUBTYPE period_t IS std_logic_vector(per_width_c - 1 DOWNTO 0); -- period is (31 down to 0)
  SUBTYPE uart_byte_t IS std_logic_vector(uart_width_c - 1 DOWNTO 0); -- one UART byte (data bits) (7 downto 0)
  SUBTYPE register_byte_t IS --note: same type as uart_byte_t so a uart byte can go straight in to a register port
    std_logic_vector(register_width_c - 1 DOWNTO 0); -- one register byte (7 downto 0) 

  --Byte ranges of the period
  SUBTYPE period_byte_0_range_t IS natural
    RANGE 1 * register_width_c - 1 DOWNTO 0 * register_width_c; --byte 0 , BCD dig 1,0
  SUBTYPE period_byte_1_range_t IS natural
    RANGE 2 * register_width_c - 1 DOWNTO 1 * register_width_c; --byte 1 , BCD dig 3,2
  SUBTYPE period_byte_2_range_t IS natural
    RANGE 3 * register_width_c - 1 DOWNTO 2 * register_width_c; --byte 2 , BCD dig 5,3
  SUBTYPE period_byte_3_range_t IS natural
    RANGE 4 * register_width_c - 1 DOWNTO 3 * register_width_c; --byte 3 , BCD dig 7,6

  --Places of the read-only registers 
  CONSTANT ro_place_status_c : natural := 0; --STATUS address 0x8 
  CONSTANT ro_place_period_byte_0_c : natural := 1; --period byte 0 address 0x9
  CONSTANT ro_place_period_byte_1_c : natural := 2; --period byte 1 address 0xA
  CONSTANT ro_place_period_byte_2_c : natural := 3; --period byte 2 address 0xB
  CONSTANT ro_place_period_byte_3_c : natural := 4; --period byte 3 address 0xC
  CONSTANT ro_place_sine_sample_c : natural := 5; --sine sample address 0xD
  CONSTANT ro_place_reserved_e_c : natural := 6; --reserved address 0xE
  CONSTANT ro_place_reserved_f_c : natural := 7; --reserved address 0xF

  CONSTANT baud_select_9600_c : std_logic := '0'; --fixed value for the uart bc no reg bit drives it

  -- a byte of all zeros to put on the read-only regs that have no source yet
  CONSTANT ro_value_none_c : register_byte_t := (OTHERS => '0'); -- to be put on STATUS, sine sample , OxE and 0xF

  --components: tells the compiler the ports of a block 

  COMPONENT rst_sync_e IS
    PORT(
      clk_i : IN std_logic;
      rst_i : IN std_logic;
      rst_o : OUT std_logic --synchronized reset
    );
  END COMPONENT rst_sync_e;

  COMPONENT datapath_top IS
    PORT(
      clk_i : IN std_logic; 
      rst_i : IN std_logic;
      sensor_i : IN std_logic; -- raw sensor
      period_o : OUT period_t; -- BCD count grows by 1 every microsecond
      latch_o : OUT std_logic -- fsm sets it 1 for one cp after a whole period is counter and it clears on the same rising edge
    );
  END COMPONENT datapath_top;

  COMPONENT uart_top_br_e IS
    PORT(
      clk_i : IN std_logic;
      rst_i : IN std_logic;
      rx_i : IN std_logic; --line coming from the pc
      tx_o : OUT std_logic; --line going to the pc
      start_tx_i : IN std_logic; -- one cp pulse that starts sending ascii_i
      reg_bit_i : IN std_logic; --baud rate bit
      rx_ready_o : OUT std_logic; --is a pulse in the middle of a valid stop meaning ascii_o is new
      tx_ready_o : OUT std_logic; --a pulse after the stop bit meaning that byte has been sent
      test_o : OUT std_logic; --for oscilloscope
      ascii_i : IN uart_byte_t; --byte to send 8bits
      ascii_o : OUT uart_byte_t --byte recived 8bits
    );
  END COMPONENT uart_top_br_e;

  COMPONENT regblock_e IS
    PORT(
      clk_i : IN std_logic;
      rst_i : IN std_logic;
      rx_data_i : IN register_byte_t; --received characters
      rx_valid_i : IN std_logic; --pulse that says its new

      tx_busy_i : IN std_logic; -- tells the block whether the transmitter is still working

      tx_data_o : OUT register_byte_t; --next character of the reply
      tx_start_o : OUT std_logic; --a pulse that says send it
      ro_regs_i : IN ro_array_t;  --8bytes the pc can only read (0x8 to 0xF)
      rw_regs_o : OUT rw_array_t; --8bytes the pc can write (0x0 to 0x7)
      err_o : OUT std_logic --signals an invalid command 
    );
  END COMPONENT regblock_e;


  --used for the testbench to put dut : gcsg_top_e
  COMPONENT gcsg_top_e IS
    PORT(
      clk_i : IN std_logic;
      rst_i : IN std_logic;
      sensor_i : IN std_logic;
      rx_i : IN std_logic; --line coming from the pc
      tx_o : OUT std_logic; --line going to the pc
      test_o : OUT std_logic; --UART for oscilloscope
      err_o : OUT std_logic --signals an invalid command
    );
  END COMPONENT gcsg_top_e;
END PACKAGE gcsg_pkg;
