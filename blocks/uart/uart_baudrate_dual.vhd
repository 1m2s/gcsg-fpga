library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.uart_p.all;

entity uart_baudrate_dual_e is
    port (
        clk_i      : in  std_logic; --! Base clock (125 MHz)
        rst_i      : in  std_logic; --! Asynchronous active-high reset
        br_start_i : in  std_logic; --! 1-cycle pulse to restart counter (RX only; tie '0' for TX)
        reg_bit_i  : in  std_logic; --! Baud select from register: '0' = 9600, '1' = 19200
        br_2_o     : out std_logic; --! 1-cycle pulse at middle of bit period
        brx_o      : out std_logic; --! 1-cycle pulse at start of bit period
        test_o     : out std_logic  --! Monitor output
    );
end entity uart_baudrate_dual_e;

architecture uart_baudrate_dual_a of uart_baudrate_dual_e is
    signal cnt_i_s   : integer range br_max_cnt_c downto 0;
    signal cnt_end_s : integer range br_max_cnt_c downto 0;
    signal cnt_mid_s : integer range br_max_cnt_c downto 0;
begin

    --! Select end and midpoint values based on config register bit
    cnt_end_s <= br_9600_c   when (reg_bit_i = '0') else br_19200_c;
    cnt_mid_s <= br_9600_2_c when (reg_bit_i = '0') else br_19200_2_c;

    --! Free-running / restartable bit-period counter
    p_baud_cnt : process(clk_i, rst_i)
    begin
        if (rst_i = '1') then
            cnt_i_s <= 0;
        elsif rising_edge(clk_i) then
            if (cnt_i_s >= cnt_end_s - 1 or br_start_i = '1') then
                cnt_i_s <= 0;
            else
                cnt_i_s <= cnt_i_s + 1;
            end if;
        end if;
    end process p_baud_cnt;

    --! Strictly 1-clock-cycle pulsed-logic enable outputs
    br_2_o <= '1' when (cnt_i_s = cnt_mid_s) else '0';
    brx_o  <= '1' when (cnt_i_s = 0)         else '0';
    test_o <= '1' when (cnt_i_s = 1)         else '0';

end architecture uart_baudrate_dual_a;
