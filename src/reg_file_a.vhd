--! @file  reg_file_a.vhd
--! @brief  Architecture of the register file
--! @author  M.Sellami
--------------------------------------------------------------------------

--! @brief Address decoder with the read value, and the flip-flops of CTRL
ARCHITECTURE reg_file_a OF reg_file_e IS

  SIGNAL ctrl_s : ctrl_bits_t; --! the stored bits of CTRL, from flip-flops
  SIGNAL addr_ok_s : std_logic; --! '1': a register is at addr_i
  SIGNAL writable_s : std_logic; --! '1': the register at addr_i is writable
  SIGNAL read_data_s : reg_data_t; --! content of the register at addr_i

BEGIN

  ------------------------------------------------------------------------
  -- Address decoder and read value
  ------------------------------------------------------------------------

  --! @brief One WHEN per register: it is there, it is writable, its content
  addr_decode_p : PROCESS(addr_i, ctrl_s)
  BEGIN
    -- defaults: no register at this address, every bit reads as '0'
    addr_ok_s <= '0';
    writable_s <= '0';
    read_data_s <= (OTHERS => '0');
    CASE addr_i IS
      WHEN reg_addr_id_c =>
        -- read only, a fixed value without flip-flops
        addr_ok_s <= '1';
        read_data_s <= reg_id_value_c;
      WHEN reg_addr_ctrl_c =>
        addr_ok_s <= '1';
        writable_s <= '1';
        -- the bits above the stored ones keep the '0' of the default
        read_data_s(ctrl_bit_count_c - 1 DOWNTO 0) <= ctrl_s;
      WHEN OTHERS =>
        -- no register here, the defaults stay
        NULL;
    END CASE;
  END PROCESS addr_decode_p;

  ------------------------------------------------------------------------
  -- Register CTRL
  ------------------------------------------------------------------------

  --! @brief Takes the low bits of write_data_i at a write to CTRL
  ctrl_write_p : PROCESS(clk_i, rst_i)
  BEGIN
    IF (rst_i = '1') THEN
      -- stream off, 9600 baud, 1 kHz, full amplitude
      ctrl_s <= (OTHERS => '0');
    ELSIF (clk_i'event AND clk_i = '1') THEN
      IF (write_enable_i = '1' AND addr_i = reg_addr_ctrl_c) THEN
        ctrl_s <= write_data_i(ctrl_bit_count_c - 1 DOWNTO 0);
      END IF;
    END IF;
  END PROCESS ctrl_write_p;

  ------------------------------------------------------------------------
  -- output processing
  ------------------------------------------------------------------------

  addr_ok_o <= addr_ok_s;
  writable_o <= writable_s;
  read_data_o <= read_data_s;
  stream_enable_o <= ctrl_s(ctrl_stream_bit_c);
  baud_select_o <= ctrl_s(ctrl_baud_bit_c);
  frequency_select_o <= ctrl_s(ctrl_frequency_bit_c);
  amplitude_select_o <= ctrl_s(ctrl_amplitude_bit_c);

END reg_file_a;