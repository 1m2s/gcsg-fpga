LIBRARY ieee;
  USE ieee.std_logic_1164.ALL; --to get std logic
LIBRARY work;
  USE work.gcsg_pkg.ALL;

ENTITY gcsg_top_e IS
  PORT(
    clk_i : IN std_logic; --board clk 125Mhz
    rst_i : IN std_logic;
    sensor_i : IN std_logic;
    rx_i : IN std_logic; --line from pc
    tx_o : OUT std_logic; --line to the pc
    test_o : OUT std_logic; --test pin that shows uarts monitor signal (receiver and baud gen)
    err_o : OUT std_logic -- a pulse when pc send invalid command
  );
END gcsg_top_e;
