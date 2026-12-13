--! @file  vga_image_e.vhd
--! @brief  Entity of the VGA image block
--! @author  M.Sellami
--------------------------------------------------------------------------

LIBRARY ieee;
  USE ieee.std_logic_1164.ALL;
  USE ieee.numeric_std.ALL;
LIBRARY work;
  USE work.gcsg_pkg.ALL;

--! @brief Gives the colour of every pixel: the sine table as a curve
ENTITY vga_image_e IS
  PORT(
    clk_i : IN std_logic; --! 125 MHz clock
    rst_i : IN std_logic; --! asynchronous reset, high active
    line_count_i : IN vga_line_count_t; --! line now in the frame
    pixel_count_i : IN vga_pixel_count_t; --! pixel now in the line
    black_i : IN std_logic; --! '1': the pixel now is not visible
    frequency_select_i : IN std_logic; --! '0' = 1 kHz, '1' = 2 kHz
    amplitude_select_i : IN std_logic; --! '0' = full, '1' = half
    red_o : OUT vga_red_t; --! red value of the pixel
    green_o : OUT vga_green_t; --! green value of the pixel
    blue_o : OUT vga_blue_t --! blue value of the pixel
  );
END vga_image_e;