--! @file  reg_file_a.vhd
--! @brief  Architecture of the register file
--! @author  M.Sellami
--------------------------------------------------------------------------

--! @brief Address decoder with the read value, and the flip-flops of CTRL
ARCHITECTURE reg_file_a OF reg_file_e IS
  --the only memory block 4 flipflops of ctrl
  SIGNAL ctrl_s : ctrl_bits_t; --! the stored bits of CTRL, from flip-flops
  --these signals are the answers of addr_decode_p they r plain logic
  SIGNAL addr_ok_s : std_logic; --! '1': a register is at addr_i
  SIGNAL writable_s : std_logic; --! '1': the register at addr_i is writable
  SIGNAL read_data_s : reg_data_t; --! content of the register at addr_i

BEGIN

  ------------------------------------------------------------------------
  -- Address decoder and read value
  ------------------------------------------------------------------------
  -- it looks at the address and says is there a register there
  -- can it be written, what is in it
  -- it stores nothing  
  --! @brief One WHEN per register: it is there, it is writable, its content
  addr_decode_p : PROCESS(addr_i, ctrl_s) -- no clk,FF.process is combinational
  BEGIN
    -- defaults: no register at this address, every bit reads as '0'
    --they give each signal a value in every case, so no latch is made
    addr_ok_s <= '0';
    writable_s <= '0';
    read_data_s <= (OTHERS => '0');
    CASE addr_i IS -- picks branch by the address
      WHEN reg_addr_id_c => --address is 00, register id
        -- read only, a fixed value without flip-flops
        addr_ok_s <= '1'; -- a register is here
        --writable_s keeps its default value because the reg is read only
        read_data_s <= reg_id_value_c; -- the content is the constant 
        -- no FF is needed for a fixed value
      WHEN reg_addr_ctrl_c => --address is 01, the ctrl register
        addr_ok_s <= '1'; -- a reg is here
        writable_s <= '1'; -- it can be written
        -- bit 3 to 0 are the stored bits, bits 7 to 4 keep the '0' of default
        read_data_s(ctrl_bit_count_c - 1 DOWNTO 0) <= ctrl_s;
      WHEN OTHERS => -- all other 254 addresses. NULL "do nothing"
        -- no register here, the defaults stay a case cover every value
        -- so we need WHEN OTHERS
        NULL;
    END CASE;
  END PROCESS addr_decode_p;

  ------------------------------------------------------------------------
  -- Register CTRL
  ------------------------------------------------------------------------

  --! @brief Takes the low bits of write_data_i at a write to CTRL
  ctrl_write_p : PROCESS(clk_i, rst_i) -- since there is a clk its FF
  BEGIN
    IF (rst_i = '1') THEN
      -- stream off, 9600 baud, 1 kHz, full amplitude as default
      ctrl_s <= (OTHERS => '0'); -- all 4 bits 0
    ELSIF (clk_i'event AND clk_i = '1') THEN
      IF (write_enable_i = '1' AND addr_i = reg_addr_ctrl_c) THEN 
      -- if write driven by cmd_dec is 1 and addr_i is the one of CTRL
        ctrl_s <= write_data_i(ctrl_bit_count_c - 1 DOWNTO 0);
        --every write load all four flip-flops at once, each with its own value bits 7 to 4 are dropped
      END IF; -- no else if condition is false the flipflops keep their value
    END IF;
  END PROCESS ctrl_write_p;

  ------------------------------------------------------------------------
  -- output processing
  ------------------------------------------------------------------------

  addr_ok_o <= addr_ok_s; -- copy answer to port
  writable_o <= writable_s; -- copy answer to port
  read_data_o <= read_data_s; -- copy answer to port
  stream_enable_o <= ctrl_s(ctrl_stream_bit_c); -- picks bit0 of ctrl_s stream
  baud_select_o <= ctrl_s(ctrl_baud_bit_c); -- picks bit1 of ctrl_s baud
  frequency_select_o <= ctrl_s(ctrl_frequency_bit_c); -- picks bit2 of ctrl_s freq
  amplitude_select_o <= ctrl_s(ctrl_amplitude_bit_c); -- picks bit3 of ctrl_s amp

END reg_file_a;