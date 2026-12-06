library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.uart_p.all;

entity tb_uart_top_br_e is
end entity tb_uart_top_br_e;

architecture sim_a of tb_uart_top_br_e is
    constant c_clk_period : time := 8 ns; -- 125 MHz
    constant c_bit_9600   : time := br_9600_c  * c_clk_period; -- 104,168 ns
    constant c_bit_19200  : time := br_19200_c * c_clk_period; --  52,080 ns

    signal clk_s          : std_logic := '0';
    signal rst_s          : std_logic := '1'; -- Active-high reset asserted at startup
    signal reg_bit_s      : std_logic := '0';

    signal use_loopback_s : boolean   := true;
    signal pc_tx_s        : std_logic := '1';
    signal rx_mux_s       : std_logic;
    signal tx_o_s         : std_logic;

    signal start_tx_s     : std_logic := '0';
    signal rx_ready_s     : std_logic;
    signal tx_ready_s     : std_logic;
    signal test_o_s       : std_logic;
    signal ascii_i_s      : std_logic_vector(uart_width_c - 1 downto 0) := (others => '0');
    signal ascii_o_s      : std_logic_vector(uart_width_c - 1 downto 0);

    -- Monitor tracking and error counting signals
    signal rx_last_byte_s : std_logic_vector(uart_width_c - 1 downto 0) := (others => '0');
    signal rx_count_s     : natural := 0;
    signal tx_count_s     : natural := 0;
    signal rx_mon_err_s   : natural := 0;
    signal tx_mon_err_s   : natural := 0;
    signal sim_done_s     : boolean := false;
begin

    --! 125 MHz clock generator
    p_clk : process
    begin
        if not sim_done_s then
            clk_s <= '0';
            wait for c_clk_period / 2;
            clk_s <= '1';
            wait for c_clk_period / 2;
        else
            wait;
        end if;
    end process p_clk;

    --! Switch RX between internal loopback and external PC stimulus
    rx_mux_s <= tx_o_s when use_loopback_s else pc_tx_s;

    --! Device Under Test (DUT)
    u_dut : entity work.uart_top_br_e(uart_top_br_a)
        port map (
            clk_i      => clk_s,
            rst_i      => rst_s,
            rx_i       => rx_mux_s,
            tx_o       => tx_o_s,
            start_tx_i => start_tx_s,
            reg_bit_i  => reg_bit_s,
            rx_ready_o => rx_ready_s,
            tx_ready_o => tx_ready_s,
            test_o     => test_o_s,
            ascii_i    => ascii_i_s,
            ascii_o    => ascii_o_s
        );

    --! Monitor: verifies rx_ready_o is strictly 1 clock cycle (8 ns) and captures byte
    p_rx_monitor : process
        variable v_cycles : natural;
    begin
        wait until rising_edge(clk_s) and rx_ready_s = '1';
        rx_last_byte_s <= ascii_o_s;
        rx_count_s     <= rx_count_s + 1;

        v_cycles := 1;
        loop
            wait until rising_edge(clk_s);
            exit when rx_ready_s = '0';
            v_cycles := v_cycles + 1;
        end loop;

        if v_cycles /= 1 then
            rx_mon_err_s <= rx_mon_err_s + 1;
            report "ERROR: rx_ready_o stayed high for " & integer'image(v_cycles) & " cycles (must be 1)!"
                severity error;
        end if;
    end process p_rx_monitor;

    --! Monitor: verifies tx_ready_o is strictly 1 clock cycle (8 ns)
    p_tx_monitor : process
        variable v_cycles : natural;
    begin
        wait until rising_edge(clk_s) and tx_ready_s = '1';
        tx_count_s <= tx_count_s + 1;

        v_cycles := 1;
        loop
            wait until rising_edge(clk_s);
            exit when tx_ready_s = '0';
            v_cycles := v_cycles + 1;
        end loop;

        if v_cycles /= 1 then
            tx_mon_err_s <= tx_mon_err_s + 1;
            report "ERROR: tx_ready_o stayed high for " & integer'image(v_cycles) & " cycles (must be 1)!"
                severity error;
        end if;
    end process p_tx_monitor;

    --! Main Verification Sequence
    p_stim : process
        type byte_arr_t is array (natural range <>) of std_logic_vector(uart_width_c - 1 downto 0);
        constant c_bcd_seq : byte_arr_t(0 to 4) := (x"15", x"67", x"84", x"10", x"03");
        constant c_reg_seq : byte_arr_t(0 to 3) := (x"F1", x"98", x"F8", x"FF");

        variable v_stim_errs  : natural := 0;
        variable v_total_errs : natural := 0;
        variable v_tx_before  : natural := 0;
        variable v_rx_before  : natural := 0;
        variable v_prev_byte  : std_logic_vector(uart_width_c - 1 downto 0);

        procedure check(constant c_cond : in boolean; constant c_msg : in string) is
        begin
            if not c_cond then
                v_stim_errs := v_stim_errs + 1;
                report "ERROR: " & c_msg severity error;
            end if;
        end procedure check;

        -- Send 1 byte via TX and verify RX receives it in loopback mode
        procedure tx_loopback_check(constant c_byte : in std_logic_vector(uart_width_c - 1 downto 0)) is
            variable v_prev_rx : natural;
        begin
            v_prev_rx := rx_count_s;
            wait until rising_edge(clk_s);
            ascii_i_s  <= c_byte;
            start_tx_s <= '1';
            wait until rising_edge(clk_s);
            start_tx_s <= '0';

            -- Wait for TX done pulse (simulates DataPath sequencer handshake)
            wait until rising_edge(clk_s) and tx_ready_s = '1';
            wait until rising_edge(clk_s);

            check(rx_count_s = v_prev_rx + 1, "Loopback RX did not trigger rx_ready_o!");
            check(rx_last_byte_s = c_byte,
                  "Loopback mismatch! Expected " &
                  integer'image(to_integer(unsigned(c_byte))) &
                  ", got " & integer'image(to_integer(unsigned(rx_last_byte_s))));
        end procedure tx_loopback_check;

        -- Simulate external PC (GTKTerm) driving 8N1 serial bits on rx_i
        procedure pc_send_byte(
            constant c_byte     : in std_logic_vector(uart_width_c - 1 downto 0);
            constant c_bit_time : in time;
            constant c_stop_bit : in std_logic := '1'
        ) is
        begin
            -- Start bit ('0')
            pc_tx_s <= '0';
            wait for c_bit_time;
            -- 8 data bits, LSB first
            for b in 0 to uart_width_c - 1 loop
                pc_tx_s <= c_byte(b);
                wait for c_bit_time;
            end loop;
            -- Stop bit
            pc_tx_s <= c_stop_bit;
            wait for c_bit_time;
            pc_tx_s <= '1';
        end procedure pc_send_byte;
    begin
        -- Active-high asynchronous reset
        rst_s          <= '1';
        reg_bit_s      <= '0'; -- Start at 9600 baud
        use_loopback_s <= true;
        pc_tx_s        <= '1';
        wait for 100 ns;
        check(tx_o_s = '1', "tx_o must be idle-high during active-high reset!");
        rst_s          <= '0';
        wait for 100 ns;

        -- TEST 1: Task 1 (DataPath multi-byte BCD TX sequence at 9600 baud)
        report "TEST 1: 9600 baud Task 1 BCD Sequence (15 67 84 10 03)";
        for i in c_bcd_seq'range loop
            tx_loopback_check(c_bcd_seq(i));
        end loop;

        -- TEST 2: Task 2 (Seamless back-to-back PC RX frames at 9600 baud, zero idle gap)
        report "TEST 2: 9600 baud Back-to-Back PC RX (F1, 98, F8, FF)";
        use_loopback_s <= false;
        wait for 2 us;
        for i in c_reg_seq'range loop
            pc_send_byte(c_reg_seq(i), c_bit_9600, '1');
            check(rx_last_byte_s = c_reg_seq(i),
                  "Back-to-back RX mismatch at index " & integer'image(i));
        end loop;

        -- TEST 3: Switch to 19200 baud (reg_bit_i = '1') and verify loopback
        report "TEST 3: 19200 baud Loopback (0x55, 0xAA, 0x00, 0xFF)";
        use_loopback_s <= true;
        wait until rising_edge(clk_s);
        reg_bit_s <= '1';
        wait for 2 us;
        tx_loopback_check(x"55");
        tx_loopback_check(x"AA");
        tx_loopback_check(x"00");
        tx_loopback_check(x"FF");

        -- TEST 4: Simultaneous Full-Duplex (TX running while RX receives from PC)
        report "TEST 4: 19200 baud Simultaneous Full-Duplex TX (0xA5) + RX (0xF2)";
        use_loopback_s <= false;
        wait for 2 us;
        v_tx_before := tx_count_s;

        wait until rising_edge(clk_s);
        ascii_i_s  <= x"A5";
        start_tx_s <= '1';
        wait until rising_edge(clk_s);
        start_tx_s <= '0';

        wait for 20 us;
        pc_send_byte(x"F2", c_bit_19200, '1');
        wait for 200 us;

        check(rx_last_byte_s = x"F2", "Full-duplex RX failed!");
        check(tx_count_s = v_tx_before + 1, "Full-duplex TX did not complete cleanly!");

        -- TEST 5: Idle RX Glitch Rejection (200 ns low spike must not produce a byte)
        report "TEST 5: 9600 baud Idle RX Glitch Rejection (200 ns low pulse) + Recovery";
        reg_bit_s   <= '0';
        wait for 2 us;
        v_rx_before := rx_count_s;
        pc_tx_s     <= '0';
        wait for 200 ns;
        pc_tx_s     <= '1';
        wait for 12 * c_bit_9600;
        check(rx_count_s = v_rx_before, "Idle RX glitch produced a false rx_ready_o pulse!");

        pc_send_byte(x"24", c_bit_9600, '1');
        wait for 2 * c_bit_9600;
        check(rx_count_s = v_rx_before + 1 and rx_last_byte_s = x"24",
              "Receiver did not recover cleanly after glitch!");

        -- TEST 6: Framing Error Rejection (stop bit = '0' must not pulse rx_ready_o or overwrite ascii_o)
        report "TEST 6: 9600 baud Framing Error Rejection (stop='0') + Recovery";
        v_rx_before := rx_count_s;
        v_prev_byte := ascii_o_s;
        pc_send_byte(x"81", c_bit_9600, '0');
        wait for 3 * c_bit_9600;
        check(rx_count_s = v_rx_before, "Framing error (stop='0') should not trigger rx_ready_o!");
        check(ascii_o_s = v_prev_byte, "Framing error (stop='0') overwrote ascii_o!");

        pc_send_byte(x"42", c_bit_9600, '1');
        wait for 2 * c_bit_9600;
        check(rx_count_s = v_rx_before + 1 and rx_last_byte_s = x"42",
              "Receiver did not recover cleanly after framing error!");

        -- Final summary
        wait for 100 ns;
        v_total_errs := v_stim_errs + rx_mon_err_s + tx_mon_err_s;
        if v_total_errs = 0 then
            report "ALL UART SIGN-OFF TESTS PASSED (0 ERRORS)!" severity note;
        else
            report "UART SIGN-OFF FAILED WITH " & integer'image(v_total_errs) & " ERROR(S)!"
                severity failure;
        end if;

        sim_done_s <= true;
        wait;
    end process p_stim;

end architecture sim_a;
