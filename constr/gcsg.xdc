#------------------------------------------------------------------------------
# File:   gcsg.xdc
# Brief:  Pins and timing constraints of the top level gcsg_top_e of the
#         integrated group design (branch team-project-integrated)
# Board:  Digilent ZYBO Rev B, device xc7z010clg400-1
# Author: Mohamed Sellami
# Pins:   master file of the Moodle course, "This file is a general .xdc
#         for the ZYBO Rev B board"
#
# A pin line is the line of the master file with the port name changed.
# The comment line above it is the comment of the master file for the pin.
# The pins are the ones of constr/gcsg.xdc on main, with the port names of
# the group design. New here: err_o.
#------------------------------------------------------------------------------

#------------------------------------------------------------------------------
# Clock: 125 MHz from the board, clock period 8 ns
#------------------------------------------------------------------------------

#IO_L11P_T1_SRCC_35 Sch=sysclk
set_property -dict { PACKAGE_PIN L16   IOSTANDARD LVCMOS33 } \
    [get_ports { clk_i }];
create_clock -add -name sys_clk_pin -period 8.000 -waveform {0.000 4.000} \
    [get_ports { clk_i }];

#------------------------------------------------------------------------------
# Reset button: BTN0, high active
#------------------------------------------------------------------------------

#IO_L20N_T3_34 Sch=BTN0
set_property -dict { PACKAGE_PIN R18   IOSTANDARD LVCMOS33 } \
    [get_ports { rst_i }];

#------------------------------------------------------------------------------
# Light gate: one wire on Pmod JD
#------------------------------------------------------------------------------

#IO_L5P_T0_34 Sch=JD1_P
# CHECK IN LAB: upper row is taken here. Wire in the lower row: pin U14
# (Sch=JD3_P, Pmod pin JD7)
set_property -dict { PACKAGE_PIN T14   IOSTANDARD LVCMOS33 } \
    [get_ports { sensor_i }];

#------------------------------------------------------------------------------
# UART: adapter on Pmod JE, its TX to rx_i, its RX to tx_o
#------------------------------------------------------------------------------

#IO_L4P_T0_34 Sch=JE1
# CHECK IN LAB: upper row is taken here. Wire in the lower row: pin V13
# (Sch=JE7). Wires the other way round: W16 (Sch=JE2) or U17 (Sch=JE8)
set_property -dict { PACKAGE_PIN V12   IOSTANDARD LVCMOS33 } \
    [get_ports { rx_i }];
# Pull-up: keeps the line at '1', the idle level, when the adapter
# is not plugged in, so the receiver does not read noise as bytes.
set_property PULLUP true [get_ports { rx_i }];

#IO_L18N_T2_34 Sch=JE2
# CHECK IN LAB: upper row is taken here. Wire in the lower row: pin U17
# (Sch=JE8). Wires the other way round: V12 (Sch=JE1) or V13 (Sch=JE7)
set_property -dict { PACKAGE_PIN W16   IOSTANDARD LVCMOS33 } \
    [get_ports { tx_o }];

#------------------------------------------------------------------------------
# Test pins for the oscilloscope, Pmod JC: test monitor of the UART and
# the error pulse of the Registers (one clock period, too short for an LED)
#------------------------------------------------------------------------------

#IO_L10P_T1_34 Sch=JC1_P
set_property -dict { PACKAGE_PIN V15   IOSTANDARD LVCMOS33 } \
    [get_ports { test_o }];

#IO_L10N_T1_34 Sch=JC1_N
# CHECK IN LAB: this pin is new in this file. Its line was written without
# the master file at hand: compare it with the master file before the run.
set_property -dict { PACKAGE_PIN W15   IOSTANDARD LVCMOS33 } \
    [get_ports { err_o }];

#------------------------------------------------------------------------------
# Sine value: 8 bits on Pmod JB, bit 0 first
#------------------------------------------------------------------------------

#IO_L15P_T2_DQS_34 Sch=JB1_p
set_property -dict { PACKAGE_PIN T20   IOSTANDARD LVCMOS33 } \
    [get_ports { sine_value_o[0] }];
#IO_L15N_T2_DQS_34 Sch=JB1_N
set_property -dict { PACKAGE_PIN U20   IOSTANDARD LVCMOS33 } \
    [get_ports { sine_value_o[1] }];
#IO_L16P_T2_34 Sch=JB2_P
set_property -dict { PACKAGE_PIN V20   IOSTANDARD LVCMOS33 } \
    [get_ports { sine_value_o[2] }];
#IO_L16N_T2_34 Sch=JB2_N
set_property -dict { PACKAGE_PIN W20   IOSTANDARD LVCMOS33 } \
    [get_ports { sine_value_o[3] }];
#IO_L17P_T2_34 Sch=JB3_P
set_property -dict { PACKAGE_PIN Y18   IOSTANDARD LVCMOS33 } \
    [get_ports { sine_value_o[4] }];
#IO_L17N_T2_34 Sch=JB3_N
set_property -dict { PACKAGE_PIN Y19   IOSTANDARD LVCMOS33 } \
    [get_ports { sine_value_o[5] }];
#IO_L22P_T3_34 Sch=JB4_P
set_property -dict { PACKAGE_PIN W18   IOSTANDARD LVCMOS33 } \
    [get_ports { sine_value_o[6] }];
#IO_L22N_T3_34 Sch=JB4_N
set_property -dict { PACKAGE_PIN W19   IOSTANDARD LVCMOS33 } \
    [get_ports { sine_value_o[7] }];

#------------------------------------------------------------------------------
# VGA: red 5 bits, green 6 bits, blue 5 bits, HSYNC and VSYNC
#------------------------------------------------------------------------------

#IO_L7P_T1_AD2P_35 Sch=VGA_R1
set_property -dict { PACKAGE_PIN M19   IOSTANDARD LVCMOS33 } \
    [get_ports { red_o[0] }];
#IO_L9N_T1_DQS_AD3N_35 Sch=VGA_R2
set_property -dict { PACKAGE_PIN L20   IOSTANDARD LVCMOS33 } \
    [get_ports { red_o[1] }];
#IO_L17P_T2_AD5P_35 Sch=VGA_R3
set_property -dict { PACKAGE_PIN J20   IOSTANDARD LVCMOS33 } \
    [get_ports { red_o[2] }];
#IO_L18N_T2_AD13N_35 Sch=VGA_R4
set_property -dict { PACKAGE_PIN G20   IOSTANDARD LVCMOS33 } \
    [get_ports { red_o[3] }];
#IO_L15P_T2_DQS_AD12P_35 Sch=VGA_R5
set_property -dict { PACKAGE_PIN F19   IOSTANDARD LVCMOS33 } \
    [get_ports { red_o[4] }];
#IO_L14N_T2_AD4N_SRCC_35 Sch=VGA_G0
set_property -dict { PACKAGE_PIN H18   IOSTANDARD LVCMOS33 } \
    [get_ports { green_o[0] }];
#IO_L14P_T2_SRCC_34 Sch=VGA_G1
set_property -dict { PACKAGE_PIN N20   IOSTANDARD LVCMOS33 } \
    [get_ports { green_o[1] }];
#IO_L9P_T1_DQS_AD3P_35 Sch=VGA_G2
set_property -dict { PACKAGE_PIN L19   IOSTANDARD LVCMOS33 } \
    [get_ports { green_o[2] }];
#IO_L10N_T1_AD11N_35 Sch=VGA_G3
set_property -dict { PACKAGE_PIN J19   IOSTANDARD LVCMOS33 } \
    [get_ports { green_o[3] }];
#IO_L17N_T2_AD5N_35 Sch=VGA_G4
set_property -dict { PACKAGE_PIN H20   IOSTANDARD LVCMOS33 } \
    [get_ports { green_o[4] }];
#IO_L15N_T2_DQS_AD12N_35 Sch=VGA=G5
set_property -dict { PACKAGE_PIN F20   IOSTANDARD LVCMOS33 } \
    [get_ports { green_o[5] }];
#IO_L14N_T2_SRCC_34 Sch=VGA_B1
set_property -dict { PACKAGE_PIN P20   IOSTANDARD LVCMOS33 } \
    [get_ports { blue_o[0] }];
#IO_L7N_T1_AD2N_35 Sch=VGA_B2
set_property -dict { PACKAGE_PIN M20   IOSTANDARD LVCMOS33 } \
    [get_ports { blue_o[1] }];
#IO_L10P_T1_AD11P_35 Sch=VGA_B3
set_property -dict { PACKAGE_PIN K19   IOSTANDARD LVCMOS33 } \
    [get_ports { blue_o[2] }];
#IO_L14P_T2_AD4P_SRCC_35 Sch=VGA_B4
set_property -dict { PACKAGE_PIN J18   IOSTANDARD LVCMOS33 } \
    [get_ports { blue_o[3] }];
#IO_L18P_T2_AD13P_35 Sch=VGA_B5
set_property -dict { PACKAGE_PIN G19   IOSTANDARD LVCMOS33 } \
    [get_ports { blue_o[4] }];
#IO_L13N_T2_MRCC_34 Sch=VGA_HS
set_property -dict { PACKAGE_PIN P19   IOSTANDARD LVCMOS33 } \
    [get_ports hsync_n_o];
#IO_0_34 Sch=VGA_VS
set_property -dict { PACKAGE_PIN R19   IOSTANDARD LVCMOS33 } \
    [get_ports vsync_n_o];

#------------------------------------------------------------------------------
# Timing exceptions
#------------------------------------------------------------------------------

# rst_i is the button, it has no relation to the clock. It sets the
# two flip-flops of the reset synchronizer at once, and they
# synchronize the release (src/rst_sync_a.vhd, sync_ff_p).
set_false_path -from [get_ports { rst_i }];

# sensor_i is the light gate, it has no relation to the clock. It goes
# only into a two flip-flop synchronizer
# (blocks/datapath/src/gpio_debounce_a.vhdl, sync_ff1_s and sync_ff2_s).
set_false_path -from [get_ports { sensor_i }];

# rx_i comes from the PC, it has no relation to the clock. It goes only
# into a two flip-flop synchronizer (blocks/uart/uart_rx.vhd,
# p_fall_edge, delay_rx_s(0) and delay_rx_s(1)).
set_false_path -from [get_ports { rx_i }];

# Outputs: no clock leaves the board with them, and no device with a
# setup time is connected (UART adapter, oscilloscope, VGA screen).
set_false_path -to [get_ports { tx_o }];
set_false_path -to [get_ports { test_o }];
set_false_path -to [get_ports { err_o }];
set_false_path -to [get_ports { sine_value_o[*] }];
set_false_path -to [get_ports { red_o[*] }];
set_false_path -to [get_ports { green_o[*] }];
set_false_path -to [get_ports { blue_o[*] }];
set_false_path -to [get_ports { hsync_n_o }];
set_false_path -to [get_ports { vsync_n_o }];

#------------------------------------------------------------------------------
# Synchronizer flip-flops
#------------------------------------------------------------------------------

# ASYNC_REG marks the two flip-flops of each synchronizer, so that
# Vivado places the two next to each other. The three synchronizers have
# three kinds of names: sync_ff_1_s and sync_ff_2_s in rst_sync,
# sync_ff1_s and sync_ff2_s in the debounce block of the DataPath,
# delay_rx_s(0) and delay_rx_s(1) in the receiver of the UART.
# CHECK IN LAB: each command must find 1 cell. The cell names come from
# the VHDL signal names. The two commands of rst_sync found their cells
# in the own design; the four others were not seen in Vivado yet.
set_property ASYNC_REG TRUE \
    [get_cells -hierarchical -filter { NAME =~ "*sync_ff_1_s_reg" }];
set_property ASYNC_REG TRUE \
    [get_cells -hierarchical -filter { NAME =~ "*sync_ff_2_s_reg" }];
set_property ASYNC_REG TRUE \
    [get_cells -hierarchical -filter { NAME =~ "*sync_ff1_s_reg" }];
set_property ASYNC_REG TRUE \
    [get_cells -hierarchical -filter { NAME =~ "*sync_ff2_s_reg" }];
set_property ASYNC_REG TRUE \
    [get_cells -hierarchical -filter { NAME =~ "*delay_rx_s_reg\[0\]" }];
set_property ASYNC_REG TRUE \
    [get_cells -hierarchical -filter { NAME =~ "*delay_rx_s_reg\[1\]" }];
