library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.uart_p.all;

entity uart_tx_e is
    port (
        clk_i       : in  std_logic; --! Base clock (125 MHz)
        rst_i       : in  std_logic; --! Asynchronous active-high reset
        br_en_i     : in  std_logic; --! Bit-rate pulsed enable
        start_i     : in  std_logic; --! 1-cycle start transmission pulse from DataPath
        data_i      : in  std_logic_vector(uart_width_c - 1 downto 0); --! Byte to transmit
        finish_tx_o : out std_logic; --! 1-cycle pulse after stop bit completes
        tx_o        : out std_logic  --! Serial TX output (idle high)
    );
end entity uart_tx_e;

architecture uart_tx_a of uart_tx_e is
    type state_type_t is (
        rst_st,
        wait_st,
        start_st,
        bit0_st,
        bit1_st,
        bit2_st,
        bit3_st,
        bit4_st,
        bit5_st,
        bit6_st,
        bit7_st,
        stop_st
    );

    signal state_s, nextstate_s  : state_type_t;
    signal data_s                : std_logic_vector(uart_width_c - 1 downto 0);
    signal finish_s              : std_logic;
    signal delay_finish_s        : std_logic_vector(1 downto 0);
    signal falling_edge_finish_s : std_logic;
begin

    --! Latch outgoing data byte when start_i arrives in idle (rst_st)
    p_data_reg : process(clk_i, rst_i)
    begin
        if (rst_i = '1') then
            data_s <= (others => '0');
        elsif rising_edge(clk_i) then
            if (start_i = '1' and state_s = rst_st) then
                data_s <= data_i;
            end if;
        end if;
    end process p_data_reg;

    --! Block 1: FSM state register
    p_tx_state_reg : process(clk_i, rst_i)
    begin
        if (rst_i = '1') then
            state_s <= rst_st;
        elsif rising_edge(clk_i) then
            state_s <= nextstate_s;
        end if;
    end process p_tx_state_reg;

    --! Block 2: FSM next-state combinational logic
    p_tx_next_state : process(state_s, start_i, br_en_i)
    begin
        nextstate_s <= state_s;

        case state_s is
            when rst_st =>
                if (start_i = '1') then -- start_i must be 1 clk cycle long
                    nextstate_s <= wait_st;
                end if;

            when wait_st =>
                if (br_en_i = '1') then -- Synchronize to next baud boundary
                    nextstate_s <= start_st;
                end if;

            when start_st =>
                if (br_en_i = '1') then
                    nextstate_s <= bit0_st;
                end if;

            when bit0_st =>
                if (br_en_i = '1') then
                    nextstate_s <= bit1_st;
                end if;

            when bit1_st =>
                if (br_en_i = '1') then
                    nextstate_s <= bit2_st;
                end if;

            when bit2_st =>
                if (br_en_i = '1') then
                    nextstate_s <= bit3_st;
                end if;

            when bit3_st =>
                if (br_en_i = '1') then
                    nextstate_s <= bit4_st;
                end if;

            when bit4_st =>
                if (br_en_i = '1') then
                    nextstate_s <= bit5_st;
                end if;

            when bit5_st =>
                if (br_en_i = '1') then
                    nextstate_s <= bit6_st;
                end if;

            when bit6_st =>
                if (br_en_i = '1') then
                    nextstate_s <= bit7_st;
                end if;

            when bit7_st =>
                if (br_en_i = '1') then
                    nextstate_s <= stop_st; -- 8N1: no parity bit
                end if;

            when stop_st =>
                if (br_en_i = '1') then
                    nextstate_s <= rst_st;
                end if;

            when others =>
                nextstate_s <= rst_st;
        end case;
    end process p_tx_next_state;

    --! Block 3: Serial TX output coding (8N1, LSB first)
    tx_o <= '1'       when (state_s = stop_st or state_s = wait_st or state_s = rst_st) else
            '0'       when (state_s = start_st) else
            data_s(0) when (state_s = bit0_st)  else
            data_s(1) when (state_s = bit1_st)  else
            data_s(2) when (state_s = bit2_st)  else
            data_s(3) when (state_s = bit3_st)  else
            data_s(4) when (state_s = bit4_st)  else
            data_s(5) when (state_s = bit5_st)  else
            data_s(6) when (state_s = bit6_st)  else
            data_s(7) when (state_s = bit7_st)  else
            '1';

    --! Generate finish_tx_o pulse strictly 1 clock cycle long right after stop_st ends
    finish_s <= '1' when (state_s = stop_st) else '0';

    p_finish_edge : process(clk_i, rst_i)
    begin
        if (rst_i = '1') then
            delay_finish_s <= (others => '0');
        elsif rising_edge(clk_i) then
            delay_finish_s(0) <= finish_s;
            delay_finish_s(1) <= delay_finish_s(0);
        end if;
    end process p_finish_edge;

    falling_edge_finish_s <= delay_finish_s(1) and (not delay_finish_s(0));
    finish_tx_o           <= falling_edge_finish_s;

end architecture uart_tx_a;
