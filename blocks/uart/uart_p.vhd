library ieee;
use ieee.std_logic_1164.all;

package uart_p is
    -- System clock frequency (Zybo Zynq-7000 PL oscillator = 125 MHz -> 8 ns)
    constant clk_freq_c   : positive := 125_000_000;

    -- UART data width
    constant uart_width_c : positive := 8;

    -- Rounded bit-period counts in system clock cycles
    -- 9600 baud  @ 125 MHz: 13021 cycles (mid = 6510)
    -- 19200 baud @ 125 MHz:  6510 cycles (mid = 3255)
    constant br_9600_c    : positive := (clk_freq_c + 4800) / 9600;
    constant br_9600_2_c  : positive := br_9600_c / 2;

    constant br_19200_c   : positive := (clk_freq_c + 9600) / 19200;
    constant br_19200_2_c : positive := br_19200_c / 2;

    -- Maximum counter bound for integer range declarations
    constant br_max_cnt_c : positive := br_9600_c;
end package uart_p;
