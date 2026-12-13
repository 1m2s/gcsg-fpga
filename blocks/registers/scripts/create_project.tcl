# -----------------------------------------------------------------------------
# Creates a Vivado project for the register block and starts the simulation.
#
# Usage, in the Vivado Tcl console (use forward slashes, also on Windows):
#   cd C:/path/to/regblock
#   source scripts/create_project.tcl
# -----------------------------------------------------------------------------

set root [file normalize [file join [file dirname [info script]] ..]]

# FPGA part: Zybo (Zynq-7010). If it is not installed, take any installed part:
# for behavioral simulation the part does not matter.
set part xc7z010clg400-1
if {[llength [get_parts -quiet $part]] == 0} {
    set part [lindex [get_parts] 0]
    puts "WARNING: xc7z010clg400-1 is not installed, using $part (OK for simulation)"
}

# project lives in sim/vivado, the sources stay in src/ and tb/ (not copied)
create_project regblock [file join $root sim vivado] -part $part -force

add_files -norecurse [glob [file join $root src *.vhd]]
set_property top regblock_e [get_filesets sources_1]

add_files -fileset sim_1 -norecurse [file join $root tb regblock_tb.vhd]
set_property top regblock_tb [get_filesets sim_1]
set_property top_lib xil_defaultlib [get_filesets sim_1]

# the testbench needs about 28.5 us
set_property -name {xsim.simulate.runtime} -value {30us} -objects [get_filesets sim_1]

update_compile_order -fileset sources_1
update_compile_order -fileset sim_1

launch_simulation

# internal signals that are useful in the waveform
add_wave /regblock_tb/dut/ctrl_i0/state_s
add_wave /regblock_tb/dut/ctrl_i0/addr_s
add_wave /regblock_tb/dut/ctrl_i0/data_s
add_wave /regblock_tb/dut/ctrl_i0/we_s
add_wave /regblock_tb/dut/file_i0/regs_s
restart
run 30us
