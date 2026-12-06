library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

architecture rtl of tof_control_fsm is
    type t_state is (IDLE, FIRST_HALF, SECOND_HALF);
    signal state_s : t_state := IDLE;
begin
    process (clk_i, rst_i)
    begin
        if rst_i = '1' then
            state_s   <= IDLE;
            cnt_en_o  <= '0';
            cnt_clr_o <= '0';
            latch_o   <= '0';
        elsif rising_edge(clk_i) then
            cnt_clr_o <= '0';
            latch_o   <= '0';

            case state_s is
                when IDLE =>
                    cnt_en_o <= '0';
                    if fall_i = '1' then
                        cnt_en_o <= '1';
                        state_s  <= FIRST_HALF;
                    end if;

                when FIRST_HALF =>
                    cnt_en_o <= '1';
                    if fall_i = '1' then
                        state_s <= SECOND_HALF;
                    end if;

                when SECOND_HALF =>
                    cnt_en_o <= '1';
                    if fall_i = '1' then
                        latch_o   <= '1';
                        cnt_clr_o <= '1';
                        state_s   <= FIRST_HALF;
                    end if;
            end case;
        end if;
    end process;
end architecture rtl;