library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.uart_p.all;

entity uart_top_br_e is
    port (
        clk_i      : in  std_logic; --! Base clock (125 MHz)
        rst_i      : in  std_logic; --! Asynchronous active-high reset
        rx_i       : in  std_logic; --! Serial input from PC
        tx_o       : out std_logic; --! Serial output to PC
        start_tx_i : in  std_logic; --! 1-cycle start TX pulse from DataPath
        reg_bit_i  : in  std_logic; --! Baud select from Registers ('0'=9600, '1'=19200)
        rx_ready_o : out std_logic; --! 1-cycle pulse (mid valid stop bit): ascii_o valid
        tx_ready_o : out std_logic; --! 1-cycle pulse (after stop bit): TX byte done
        test_o     : out std_logic; --! Monitor output
        ascii_i    : in  std_logic_vector(uart_width_c - 1 downto 0); --! Byte to send (from DataPath)
        ascii_o    : out std_logic_vector(uart_width_c - 1 downto 0)  --! Received byte (to Registers)
    );
end entity uart_top_br_e;

architecture uart_top_br_a of uart_top_br_e is
    --! RX baud-generator signals (restarted on every RX start bit)
    signal br_start_s   : std_logic;
    signal br_rx_s      : std_logic;
    signal br_rx_2_s    : std_logic;
    signal test_br_rx_s : std_logic;

    --! TX baud-generator signals (free-running for full-duplex operation)
    signal br_tx_s      : std_logic;
    signal br_tx_2_s    : std_logic;
    signal test_br_tx_s : std_logic;

    signal test_rx_s    : std_logic;
begin

    --! Dedicated RX Baud-Rate Generator (restarted on falling start bit)
    u_br_rx : entity work.uart_baudrate_dual_e(uart_baudrate_dual_a)
        port map (
            clk_i      => clk_i,
            rst_i      => rst_i,
            br_start_i => br_start_s,
            reg_bit_i  => reg_bit_i,
            br_2_o     => br_rx_2_s,
            brx_o      => br_rx_s,
            test_o     => test_br_rx_s
        );

    --! Dedicated TX Baud-Rate Generator (free-running; independent of RX traffic)
    u_br_tx : entity work.uart_baudrate_dual_e(uart_baudrate_dual_a)
        port map (
            clk_i      => clk_i,
            rst_i      => rst_i,
            br_start_i => '0',
            reg_bit_i  => reg_bit_i,
            br_2_o     => br_tx_2_s,
            brx_o      => br_tx_s,
            test_o     => test_br_tx_s
        );

    --! UART Receiver (Task 2: PC -> Registers)
    u_uart_rx : entity work.uart_rx_e(uart_rx_a)
        port map (
            clk_i          => clk_i,
            rst_i          => rst_i,
            rx_i           => rx_i,
            br_i           => br_rx_s,
            br_2_i         => br_rx_2_s,
            start_br_cnt_o => br_start_s,
            rx_ready_o     => rx_ready_o,
            ascii_o        => ascii_o,
            test_o         => test_rx_s
        );

    --! UART Transmitter (Task 1: DataPath -> PC)
    u_uart_tx : entity work.uart_tx_e(uart_tx_a)
        port map (
            clk_i       => clk_i,
            rst_i       => rst_i,
            br_en_i     => br_tx_s,
            start_i     => start_tx_i,
            data_i      => ascii_i,
            finish_tx_o => tx_ready_o,
            tx_o        => tx_o
        );

    test_o <= test_rx_s or test_br_rx_s;

end architecture uart_top_br_a;
