--! @file  vga_sync_e.vhd
--! @brief  Entity of the VGA timing block
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;
LIBRARY work;
  USE work.gcsg_pkg.ALL;

--! @brief Gives the VGA timing of 640 x 480: sync pulses and the counts
ENTITY vga_sync_e IS
  PORT(
    clk_i : IN std_logic; --! 125 MHz clock
    rst_i : IN std_logic; --! asynchronous reset, high active
    hsync_n_o : OUT std_logic; --! horizontal sync, low active
    vsync_n_o : OUT std_logic; --! vertical sync, low active
    black_o : OUT std_logic; --! '1': the pixel now is not visible
    line_count_o : OUT vga_line_count_t; --! line now in the frame
    pixel_count_o : OUT vga_pixel_count_t --! pixel now in the line
  );
END vga_sync_e;