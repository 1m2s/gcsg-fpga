library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.uart_p.all;

entity uart_rx_e is
    port (
        clk_i          : in  std_logic; --! Base clock (125 MHz)
        rst_i          : in  std_logic; --! Asynchronous active-high reset
        rx_i           : in  std_logic; --! Serial RX input (idle high)
        br_i           : in  std_logic; --! Bit-rate pulsed enable (start of bit)
        br_2_i         : in  std_logic; --! Mid-bit pulsed enable (half of bit)
        start_br_cnt_o : out std_logic; --! 1-cycle pulse to restart RX baud counter
        rx_ready_o     : out std_logic; --! 1-cycle pulse in middle of valid stop bit; ascii_o valid
        ascii_o        : out std_logic_vector(uart_width_c - 1 downto 0); --! Stable received byte
        test_o         : out std_logic  --! Monitor output
    );
end entity uart_rx_e;

architecture uart_rx_a of uart_rx_e is
    type state_type_t is (
        reset_state_st,
        idle_state_st,
        startbrcnt_state_st,
        wait_state_st,
        startbit_state_st,
        bit0_state_st,
        bit1_state_st,
        bit2_state_st,
        bit3_state_st,
        bit4_state_st,
        bit5_state_st,
        bit6_state_st,
        bit7_state_st,
        stopbit_state_st
    );

    signal state_s, nextstate_s : state_type_t;

    --! 3-FF shift register: (0..1) = 2-FF synchronizer, (1..2) = synchronous falling-edge detector
    signal delay_rx_s     : std_logic_vector(2 downto 0);
    signal rx_sync_s      : std_logic;
    signal fall_edge_s    : std_logic;

    --! Double-buffered RX data registers
    signal ascii_sx       : std_logic_vector(uart_width_c - 1 downto 0);
    signal ascii_s        : std_logic_vector(uart_width_c - 1 downto 0);

    --! Finish edge detection and stop-bit validation (1-cycle pulse)
    signal finish_s       : std_logic;
    signal delay_fin_s    : std_logic_vector(1 downto 0);
    signal fall_edgefin_s : std_logic;
    signal stop_valid_s   : std_logic;
    signal rx_ready_s     : std_logic;
begin

    --! Synchronize rx_i and detect falling edge synchronously
    p_fall_edge : process(clk_i, rst_i)
    begin
        if (rst_i = '1') then
            delay_rx_s <= (others => '1'); -- UART idle line is high
        elsif rising_edge(clk_i) then
            delay_rx_s(0) <= rx_i;
            delay_rx_s(1) <= delay_rx_s(0);
            delay_rx_s(2) <= delay_rx_s(1);
        end if;
    end process p_fall_edge;

    rx_sync_s   <= delay_rx_s(1);
    fall_edge_s <= (not delay_rx_s(1)) and delay_rx_s(2);

    --! Block 1: FSM state register
    p_rx_state_reg : process(clk_i, rst_i)
    begin
        if (rst_i = '1') then
            state_s <= reset_state_st;
        elsif rising_edge(clk_i) then
            state_s <= nextstate_s;
        end if;
    end process p_rx_state_reg;

    --! Block 2: FSM next-state combinational logic
    p_rx_next_state : process(state_s, fall_edge_s, br_i, br_2_i, rx_sync_s)
    begin
        nextstate_s <= state_s;

        case state_s is
            when reset_state_st =>
                nextstate_s <= idle_state_st;

            when idle_state_st =>
                if (fall_edge_s = '1') then
                    nextstate_s <= startbrcnt_state_st;
                end if;

            when startbrcnt_state_st =>
                -- Restart RX baud counter for 1 cycle, then sync to bit boundary
                nextstate_s <= wait_state_st;

            when wait_state_st =>
                if (br_i = '1') then
                    nextstate_s <= startbit_state_st;
                end if;

            when startbit_state_st =>
                -- Validate start bit at its midpoint: if line is back high, reject glitch
                if (br_2_i = '1' and rx_sync_s = '1') then
                    nextstate_s <= idle_state_st;
                elsif (br_i = '1') then
                    nextstate_s <= bit0_state_st;
                end if;

            when bit0_state_st =>
                if (br_i = '1') then
                    nextstate_s <= bit1_state_st;
                end if;

            when bit1_state_st =>
                if (br_i = '1') then
                    nextstate_s <= bit2_state_st;
                end if;

            when bit2_state_st =>
                if (br_i = '1') then
                    nextstate_s <= bit3_state_st;
                end if;

            when bit3_state_st =>
                if (br_i = '1') then
                    nextstate_s <= bit4_state_st;
                end if;

            when bit4_state_st =>
                if (br_i = '1') then
                    nextstate_s <= bit5_state_st;
                end if;

            when bit5_state_st =>
                if (br_i = '1') then
                    nextstate_s <= bit6_state_st;
                end if;

            when bit6_state_st =>
                if (br_i = '1') then
                    nextstate_s <= bit7_state_st;
                end if;

            when bit7_state_st =>
                if (br_i = '1') then
                    nextstate_s <= stopbit_state_st;
                end if;

            when stopbit_state_st =>
                -- Leave stop bit at its midpoint so back-to-back PC frames are never missed
                if (br_2_i = '1') then
                    nextstate_s <= idle_state_st;
                end if;

            when others =>
                nextstate_s <= reset_state_st;
        end case;
    end process p_rx_next_state;

    --! Block 3: Output processing and edge detection on stop-bit state
    finish_s <= '1' when (state_s = stopbit_state_st) else '0';

    p_fin_edge : process(clk_i, rst_i)
    begin
        if (rst_i = '1') then
            delay_fin_s <= (others => '0');
        elsif rising_edge(clk_i) then
            delay_fin_s(0) <= finish_s;
            delay_fin_s(1) <= delay_fin_s(0);
        end if;
    end process p_fin_edge;

    fall_edgefin_s <= (not delay_fin_s(0)) and delay_fin_s(1);

    --! Strictly 1-clock-cycle outputs (rx_ready_o asserted only on valid stop bit)
    rx_ready_s     <= fall_edgefin_s and stop_valid_s;
    rx_ready_o     <= rx_ready_s;
    start_br_cnt_o <= '1' when (state_s = startbrcnt_state_st) else '0';

    --! Sample each data bit at its midpoint (br_2_i = '1')
    p_rx_sample : process(clk_i, rst_i)
    begin
        if (rst_i = '1') then
            ascii_sx <= (others => '0');
        elsif rising_edge(clk_i) then
            if (br_2_i = '1') then
                case state_s is
                    when bit0_state_st => ascii_sx(0) <= rx_sync_s;
                    when bit1_state_st => ascii_sx(1) <= rx_sync_s;
                    when bit2_state_st => ascii_sx(2) <= rx_sync_s;
                    when bit3_state_st => ascii_sx(3) <= rx_sync_s;
                    when bit4_state_st => ascii_sx(4) <= rx_sync_s;
                    when bit5_state_st => ascii_sx(5) <= rx_sync_s;
                    when bit6_state_st => ascii_sx(6) <= rx_sync_s;
                    when bit7_state_st => ascii_sx(7) <= rx_sync_s;
                    when others        => null;
                end case;
            end if;
        end if;
    end process p_rx_sample;

    --! Validate stop bit at midpoint; latch stable ascii_o 1 cycle before rx_ready_o
    --! Framing errors (stop bit = '0') keep ascii_o unchanged and suppress rx_ready_o
    p_rx_out_latch : process(clk_i, rst_i)
    begin
        if (rst_i = '1') then
            ascii_s      <= (others => '0');
            stop_valid_s <= '0';
        elsif rising_edge(clk_i) then
            if (state_s = stopbit_state_st and br_2_i = '1') then
                stop_valid_s <= rx_sync_s;
                if (rx_sync_s = '1') then
                    ascii_s <= ascii_sx;
                end if;
            end if;
        end if;
    end process p_rx_out_latch;

    ascii_o <= ascii_s;
    test_o  <= rx_ready_s or br_2_i;

end architecture uart_rx_a;
