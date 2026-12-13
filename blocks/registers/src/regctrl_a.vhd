-------------------------------------------------------------------------------
-- regctrl_a : architecture of regctrl_e (one clocked process, registered outputs)
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.regpkg_p.all;

architecture regctrl_a of regctrl_e is

  type state_t is (
    IDLE_ST,      -- wait for command character 'W' or 'R'
    ADDR_ST,      -- wait for address character
    DHI_ST,       -- write: wait for high data nibble
    DLO_ST,       -- write: wait for low data nibble, then write
    TX_LOAD_ST,   -- read: latch register content
    TX_START_ST,  -- read: start sending one reply character
    TX_ACK_ST     -- read: wait until UART TX has accepted the character
  );

  signal state_s    : state_t;
  signal is_write_s : std_logic;                     -- '1' = write cmd, '0' = read cmd
  signal addr_s     : std_logic_vector(3 downto 0);
  signal data_s     : std_logic_vector(7 downto 0);
  signal rbuf_s     : std_logic_vector(7 downto 0);  -- latched read data
  signal tx_idx_s   : unsigned(1 downto 0);          -- reply char 0:high 1:low 2:CR 3:LF
  signal we_s       : std_logic;
  signal tx_data_s  : std_logic_vector(7 downto 0);
  signal tx_start_s : std_logic;
  signal err_s      : std_logic;

begin

  fsm_p : process (clk_i, rst_i)
  begin
    if rst_i = '1' then
      state_s    <= IDLE_ST;
      is_write_s <= '0';
      addr_s     <= (others => '0');
      data_s     <= (others => '0');
      rbuf_s     <= (others => '0');
      tx_idx_s   <= (others => '0');
      we_s       <= '0';
      tx_data_s  <= (others => '0');
      tx_start_s <= '0';
      err_s      <= '0';

    elsif rising_edge(clk_i) then
      -- strobes are high for one clock cycle only
      we_s       <= '0';
      tx_start_s <= '0';
      err_s      <= '0';

      case state_s is

        when IDLE_ST =>
          if rx_valid_i = '1' then
            if rx_data_i = CHAR_W_UP_C or rx_data_i = CHAR_W_LO_C then
              is_write_s <= '1';
              state_s    <= ADDR_ST;
            elsif rx_data_i = CHAR_R_UP_C or rx_data_i = CHAR_R_LO_C then
              is_write_s <= '0';
              state_s    <= ADDR_ST;
            elsif rx_data_i = CHAR_CR_C or rx_data_i = CHAR_LF_C or
                  rx_data_i = CHAR_SP_C then
              null;                                 -- ignore line endings / spaces
            else
              err_s <= '1';                         -- unknown command
            end if;
          end if;

        when ADDR_ST =>
          if rx_valid_i = '1' then
            if not is_hex(rx_data_i) then
              err_s   <= '1';
              state_s <= IDLE_ST;
            elsif is_write_s = '1' and hex_to_nib(rx_data_i)(3) = '1' then
              err_s   <= '1';                       -- 0x8..0xF are read-only
              state_s <= IDLE_ST;
            else
              addr_s <= hex_to_nib(rx_data_i);
              if is_write_s = '1' then
                state_s <= DHI_ST;
              else
                state_s <= TX_LOAD_ST;
              end if;
            end if;
          end if;

        when DHI_ST =>
          if rx_valid_i = '1' then
            if is_hex(rx_data_i) then
              data_s(7 downto 4) <= hex_to_nib(rx_data_i);
              state_s            <= DLO_ST;
            else
              err_s   <= '1';
              state_s <= IDLE_ST;
            end if;
          end if;

        when DLO_ST =>
          if rx_valid_i = '1' then
            if is_hex(rx_data_i) then
              data_s(3 downto 0) <= hex_to_nib(rx_data_i);
              we_s               <= '1';            -- write in the next cycle
            else
              err_s <= '1';
            end if;
            state_s <= IDLE_ST;
          end if;

        when TX_LOAD_ST =>
          -- addr_s is stable now, so rdata_i holds the addressed register
          rbuf_s   <= rdata_i;
          tx_idx_s <= (others => '0');
          state_s  <= TX_START_ST;

        when TX_START_ST =>
          if tx_busy_i = '0' then
            case tx_idx_s is
              when "00"   => tx_data_s <= nib_to_hex(rbuf_s(7 downto 4));
              when "01"   => tx_data_s <= nib_to_hex(rbuf_s(3 downto 0));
              when "10"   => tx_data_s <= CHAR_CR_C;
              when others => tx_data_s <= CHAR_LF_C;
            end case;
            tx_start_s <= '1';
            state_s    <= TX_ACK_ST;
          end if;

        when TX_ACK_ST =>
          if tx_busy_i = '1' then                   -- UART TX took the byte
            if tx_idx_s = "11" then
              state_s <= IDLE_ST;                   -- whole reply started
            else
              tx_idx_s <= tx_idx_s + 1;
              state_s  <= TX_START_ST;
            end if;
          end if;

      end case;
    end if;
  end process fsm_p;

  we_o       <= we_s;
  addr_o     <= addr_s;
  wdata_o    <= data_s;
  tx_data_o  <= tx_data_s;
  tx_start_o <= tx_start_s;
  err_o      <= err_s;

end architecture regctrl_a;
