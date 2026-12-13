#------------------------------------------------------------------------------
# File:   run_gcsg.tcl
# Brief:  Makes a new Vivado project from the folders src/, blocks/, tb/ and
#         constr/ of the repo, one folder above this file (branch
#         team-project-integrated), and gives the commands
#         for the Tcl Console: gcsg_sim, gcsg_synth, gcsg_impl, gcsg_bit,
#         gcsg_all, gcsg_pics, gcsg_program.
#         All results go to the folder export/ of the repo.
# Use:    in the repo folder, without the window:
#           vivado -mode batch -source scripts/run_gcsg.tcl -tclargs all
#         (or sim, synth, impl, bit, pics, program instead of all), or in
#         the Tcl Console: source -notrace <repo>/scripts/run_gcsg.tcl
# Note:   Written on 5 Dec 2026 for Vivado 2024.2; it ran there without a
#         Tcl error on 5 Dec. Later on 5 Dec, in the window: gcsg_all ran
#         to the end with the table, all PASS, and gcsg_pics wrote the
#         schematic and the list. The -tclargs run (batch mode) and
#         gcsg_program are not run in Vivado yet: each such command is
#         marked UNTESTED.
#         It changes nothing in src/, blocks/, tb/ and constr/.
#         13 Dec 2026: this copy is changed for the integrated group
#         design: the file lists, the testbench list, the number of pins
#         and the names of the synchronizer cells. The copy is NOT RUN IN
#         VIVADO YET. The numbers "on 2 Dec" are from the own design.
#------------------------------------------------------------------------------

#------------------------------------------------------------------------------
# Settings
#------------------------------------------------------------------------------

# Folder of this file, and the repo one folder above it: the repo must
# hold src/, tb/ and constr/. Every path is made from this one, so the
# same file works on Linux and Windows, also in a path with a space.
set gcsg(here) [file normalize [file dirname [info script]]]
set gcsg(root) [file dirname $gcsg(here)]
# Name and folder of the new Vivado project
set gcsg(name) gcsg
set gcsg(proj) [file join $gcsg(root) vivado]
# Folder for everything that goes home on the flash drive
set gcsg(out) [file join $gcsg(root) export]
# Device of the ZYBO, top level of the design, parallel jobs of a run
set gcsg(part) xc7z010clg400-1
set gcsg(top) gcsg_top_e
set gcsg(jobs) 4
# Number of files the repo has on branch team-project-integrated: 13 in
# src/ and 20 of the teammates in blocks/ (UART 5, DataPath 8,
# Registers 7, without their testbenches)
set gcsg(src_count) 33
set gcsg(tb_count) 6
# Steps of "-tclargs all", in this order
set gcsg(steps) {sim synth impl bit export}

# Testbench entity and the number of checks it must report. Source:
# GHDL 4.1.0 on branch team-project-integrated, 13 Dec 2026: 691 checks.
# The short ones run first, the whole-system testbench runs last. The
# testbenches of the teammates in blocks/ have other result lines and
# are not in this list.
set gcsg(tbs) {
    tb_rst_sync_e    16
    tb_per_hold_e    26
    tb_vga_image_e  132
    tb_sine_gen_e    61
    tb_vga_sync_e   126
    tb_gcsg_top_e   330
}

#------------------------------------------------------------------------------
# Helpers
#------------------------------------------------------------------------------

# Whole text of a file, or an empty text when the file is not there
proc gcsg_read {path} {
    set text ""
    if {[file exists $path]} {
        set handle [open $path r]
        set text [read $handle]
        close $handle
    }
    return $text
}

# Writes a text to a file
proc gcsg_write {path text} {
    file mkdir [file dirname $path]
    set handle [open $path w]
    puts $handle $text
    close $handle
}

# Files of a folder that fit the pattern. A name that starts with a dot
# is left out: the "._" files of a Mac broke the run of 2 Dec.
proc gcsg_files {dir pattern} {
    set keep {}
    foreach path [lsort [glob -nocomplain -directory $dir -- $pattern]] {
        if {[string index [file tail $path] 0] eq "."} {
            puts "  left out (name starts with a dot): $path"
        } else {
            lappend keep $path
        }
    }
    return $keep
}

# Number of lines of a text that begin with the given word
proc gcsg_lines {text word} {
    return [regexp -all -line -- "^$word" $text]
}

# First number in the row of a report table that begins with the name,
# for example "| Slice LUTs | 334 |". Gives "?" when the row is not found.
proc gcsg_row {text name} {
    set value "?"
    regexp -- "\\|\\s*$name\\*?\\s*\\|\\s*(\[0-9.\]+)" $text -> value
    return $value
}

# Copies a file into the export folder when it is there
proc gcsg_keep {path subfolder newname} {
    global gcsg
    if {[file exists $path]} {
        file mkdir [file join $gcsg(out) $subfolder]
        file copy -force $path [file join $gcsg(out) $subfolder $newname]
    }
}

# Runs one report command and goes on when it fails
proc gcsg_report {name command} {
    if {[catch {uplevel #0 $command} message]} {
        puts "  report $name failed: $message"
    }
}

# Mode of Vivado: gui, tcl or batch, "unknown" when it cannot be read.
# rdi::mode is not in the Tcl reference (UG835), so both the variable
# and the command are tried. In the window on 5 Dec it gave gui.
# UNTESTED: batch and tcl mode.
proc gcsg_mode {} {
    if {[info exists ::rdi::mode]} {
        return $::rdi::mode
    }
    if {![catch {rdi::mode} mode]} {
        return $mode
    }
    return unknown
}

# Operating system, e.g. "Windows NT 10.0 amd64", on Linux with the name
# from /etc/os-release. Plain Tcl, the same in every Vivado version.
proc gcsg_os {} {
    global tcl_platform
    set os "$tcl_platform(os) $tcl_platform(osVersion)"
    append os " $tcl_platform(machine)"
    set text [gcsg_read /etc/os-release]
    if {[regexp -line {^PRETTY_NAME="?([^"]*)"?$} $text -> name]} {
        append os ", $name"
    }
    return $os
}

# Notes the result of a step for the table: PASS when the list of
# problems is empty, else FAIL and the problems as the reason. The other
# arguments are pairs of a column (checks err crit latch lut ff wns whs)
# and its value.
proc gcsg_result {step problems args} {
    global gcsg_res
    array unset gcsg_res $step,*
    if {[llength $problems] == 0} {
        set gcsg_res($step,state) PASS
        set gcsg_res($step,why) ""
    } else {
        set gcsg_res($step,state) FAIL
        set gcsg_res($step,why) [join $problems "; "]
    }
    foreach {column value} $args {
        set gcsg_res($step,$column) $value
    }
    return
}

# Adds a problem to the list when a value is not the one it must be
proc gcsg_want {listname what got want} {
    upvar 1 $listname problems
    if {$got ne $want} {
        lappend problems "$what $got (must be $want)"
    }
}

# Adds a problem to the list when a slack is not found or below 0
proc gcsg_slack {listname what value} {
    upvar 1 $listname problems
    if {![string is double -strict $value]} {
        lappend problems "$what not found"
    } elseif {$value < 0} {
        lappend problems "$what $value ns (must be 0 or above)"
    }
}

#------------------------------------------------------------------------------
# Simulation: all testbenches, one after the other
#------------------------------------------------------------------------------

proc gcsg_sim {} {
    global gcsg
    set simlog [file join $gcsg(proj) $gcsg(name).sim sim_1 behav xsim \
        simulate.log]
    set rows {}
    set pass 0
    set checks 0
    set count 0
    set total 0
    set first ""

    catch {close_sim -force -quiet}
    foreach {tb want} $gcsg(tbs) {
        incr count
        incr total $want
        puts "== $tb"
        set state "NO RESULT LINE"
        set got "-"

        # An old log must not be read as the result of this testbench
        catch {file delete -force $simlog}

        set_property top $tb [get_filesets sim_1]
        set_property top_lib xil_defaultlib [get_filesets sim_1]
        update_compile_order -fileset sim_1

        # The run time is -all, so this line returns when the testbench
        # has stopped its clock
        if {[catch {launch_simulation} message]} {
            set state "DID NOT RUN"
            puts $message
        }
        # Vivado keeps the log open until the simulation is closed
        catch {close_sim -force -quiet}

        set text [gcsg_read $simlog]
        gcsg_keep $simlog sim_logs $tb.log
        if {$state ne "DID NOT RUN"} {
            if {[regexp {Everything is fine: ([0-9]+) checks passed} \
                    $text -> got]} {
                if {$got == $want} {
                    set state "PASS"
                    incr pass
                    incr checks $got
                } else {
                    set state "WRONG COUNT"
                }
            } elseif {[regexp {([0-9]+) of ([0-9]+) checks failed} \
                    $text -> bad all]} {
                set state "FAILED"
                set got "$bad of $all"
            }
        }
        if {$state ne "PASS" && $first eq ""} {
            set first "$tb $state (got $got, want $want)"
        }
        lappend rows [format "%-15s %-15s got %-10s want %s" \
            $state $tb $got $want]
    }

    lappend rows ""
    lappend rows "$pass of $count pass, $checks checks"
    set summary [join $rows "\n"]
    gcsg_write [file join $gcsg(out) SIM_SUMMARY.txt] $summary
    puts ""
    puts "---------------- simulation ----------------"
    puts $summary
    puts "Must be: $count of $count pass, $total checks"
    puts "Logs: [file join $gcsg(out) sim_logs]"
    puts "Next: gcsg_synth"

    set problems {}
    if {$pass != $count} {
        lappend problems "[expr {$count - $pass}] of $count testbenches\
            fail, first: $first"
    }
    gcsg_result sim $problems checks $checks
}

#------------------------------------------------------------------------------
# Synthesis
#------------------------------------------------------------------------------

proc gcsg_synth {} {
    global gcsg
    set rundir [file join $gcsg(proj) $gcsg(name).runs synth_1]

    catch {close_design -quiet}
    catch {reset_run synth_1}
    launch_runs synth_1 -jobs $gcsg(jobs)
    wait_on_run synth_1

    set status [get_property STATUS [get_runs synth_1]]
    set progress [get_property PROGRESS [get_runs synth_1]]
    set text [gcsg_read [file join $rundir runme.log]]
    gcsg_keep [file join $rundir runme.log] logs synth_runme.log
    foreach path [glob -nocomplain -directory $rundir -- *.rpt] {
        gcsg_keep $path reports [file tail $path]
    }
    set util ""
    foreach path [glob -nocomplain -directory $rundir -- *utilization*.rpt] {
        set util [gcsg_read $path]
    }
    set errors [gcsg_lines $text {ERROR:}]
    set critical [gcsg_lines $text {CRITICAL WARNING:}]
    set latchlines [regexp -all -line -nocase -- {^WARNING:.*latch} $text]
    set latches [gcsg_row $util {Register as Latch}]
    set luts [gcsg_row $util {Slice LUTs}]
    set ffs [gcsg_row $util {Slice Registers}]

    puts ""
    puts "---------------- synthesis ----------------"
    puts "Status:            $status"
    puts "Errors:            $errors   (must be 0)"
    puts "Critical warnings: $critical  (must be 0)"
    puts "Warnings:          [gcsg_lines $text {WARNING:}]   (13 on 2 Dec)"
    puts "Latch messages:    $latchlines   (must be 0)"
    puts "Register as Latch: $latches   (must be 0)"
    puts "Slice LUTs:        $luts   (331 on 2 Dec)"
    puts "Slice Registers:   $ffs   (234 on 2 Dec)"
    puts "Log: [file join $gcsg(out) logs synth_runme.log]"
    puts "Next: gcsg_impl"

    # Every line above with "must be" is checked for the table. A run
    # that did not finish has no report, so only its errors count then.
    set problems {}
    if {$progress ne "100%" || $text eq ""} {
        lappend problems "the run did not finish (status $status)"
    }
    gcsg_want problems errors $errors 0
    gcsg_want problems "critical warnings" $critical 0
    if {[llength $problems] == 0} {
        gcsg_want problems "latch messages" $latchlines 0
        gcsg_want problems "Register as Latch" $latches 0
    }
    gcsg_result synth $problems err $errors crit $critical \
        latch $latches lut $luts ff $ffs
}

#------------------------------------------------------------------------------
# Implementation and the reports
#------------------------------------------------------------------------------

proc gcsg_impl {} {
    global gcsg
    set rundir [file join $gcsg(proj) $gcsg(name).runs impl_1]
    set rpt [file join $gcsg(out) reports]
    file mkdir $rpt

    catch {close_design -quiet}
    catch {reset_run impl_1}
    launch_runs impl_1 -jobs $gcsg(jobs)
    wait_on_run impl_1

    set status [get_property STATUS [get_runs impl_1]]
    set progress [get_property PROGRESS [get_runs impl_1]]
    set text [gcsg_read [file join $rundir runme.log]]
    gcsg_keep [file join $rundir runme.log] logs impl_runme.log
    foreach path [glob -nocomplain -directory $rundir -- *.rpt] {
        gcsg_keep $path [file join reports impl_run] [file tail $path]
    }
    set errors [gcsg_lines $text {ERROR:}]
    set critical [gcsg_lines $text {CRITICAL WARNING:}]

    puts ""
    puts "---------------- implementation ----------------"
    puts "Status:            $status"
    puts "Errors:            $errors   (must be 0)"
    puts "Critical warnings: $critical  (must be 0)"
    if {$progress ne "100%"} {
        puts "The run did not finish. Read the log:"
        puts "  [file join $gcsg(out) logs impl_runme.log]"
        gcsg_result impl [list "the run did not finish (status $status)"] \
            err $errors crit $critical
        return
    }

    open_run impl_1

    gcsg_report timing "report_timing_summary -max_paths 10\
        -report_unconstrained -file {$rpt/timing_summary.rpt}"
    gcsg_report setup "report_timing -setup -max_paths 10\
        -file {$rpt/worst_setup_paths.rpt}"
    gcsg_report hold "report_timing -hold -max_paths 10\
        -file {$rpt/worst_hold_paths.rpt}"
    gcsg_report check_timing "check_timing -verbose\
        -file {$rpt/check_timing.rpt}"
    gcsg_report utilization "report_utilization\
        -file {$rpt/utilization.rpt}"
    gcsg_report hierarchy "report_utilization -hierarchical\
        -file {$rpt/utilization_hierarchy.rpt}"
    gcsg_report io "report_io -file {$rpt/io.rpt}"
    gcsg_report drc "report_drc -file {$rpt/drc.rpt}"
    gcsg_report methodology "report_methodology\
        -file {$rpt/methodology.rpt}"
    gcsg_report cdc "report_cdc -file {$rpt/cdc.rpt}"
    gcsg_report control_sets "report_control_sets -verbose\
        -file {$rpt/control_sets.rpt}"
    gcsg_report route "report_route_status -file {$rpt/route_status.rpt}"
    gcsg_report power "report_power -file {$rpt/power.rpt}"

    set wns "?"
    set whs "?"
    catch {set wns [get_property SLACK \
        [get_timing_paths -setup -max_paths 1]]}
    catch {set whs [get_property SLACK \
        [get_timing_paths -hold -max_paths 1]]}

    # The flip-flops of the three synchronizers that carry ASYNC_REG:
    # rst_sync, the debounce block of the DataPath, the receiver of the
    # UART (the same names as in constr/gcsg.xdc)
    set marked 0
    foreach pattern {
        {NAME =~ "*sync_ff_*_s_reg"}
        {NAME =~ "*sync_ff?_s_reg"}
        {NAME =~ "*delay_rx_s_reg\[0\]"}
        {NAME =~ "*delay_rx_s_reg\[1\]"}
    } {
        catch {
            foreach cell [get_cells -hierarchical -filter $pattern] {
                set value [get_property ASYNC_REG $cell]
                if {$value eq "1" || [string equal -nocase $value "true"]} {
                    incr marked
                }
            }
        }
    }
    set latches "?"
    catch {set latches [llength [get_cells -hierarchical -quiet \
        -filter {REF_NAME =~ "LD*"}]]}

    set util [gcsg_read [file join $rpt utilization.rpt]]
    set drc [gcsg_read [file join $rpt drc.rpt]]
    set method [gcsg_read [file join $rpt methodology.rpt]]
    set luts [gcsg_row $util {Slice LUTs}]
    set ffs [gcsg_row $util {Slice Registers}]
    set reglatch [gcsg_row $util {Register as Latch}]
    set nstd [regexp -all -- {NSTD-1} $drc]
    set ucio [regexp -all -- {UCIO-1} $drc]

    puts "WNS (setup):       $wns ns   (must be 0 or above; +0.304 on 2 Dec)"
    puts "WHS (hold):        $whs ns   (must be 0 or above; +0.139 on 2 Dec)"
    puts "Slice LUTs:        $luts   (334 on 2 Dec)"
    puts "Slice Registers:   $ffs   (240 on 2 Dec)"
    puts "Register as Latch: $reglatch   (must be 0)"
    puts "Latch cells:       $latches   (must be 0)"
    puts "Block RAM Tile:    [gcsg_row $util {Block RAM Tile}]   (0)"
    puts "DSPs:              [gcsg_row $util {DSPs}]   (0)"
    puts "Bonded IOB:        [gcsg_row $util {Bonded IOB}]   (33)"
    puts "DRC NSTD-1:        $nstd times in drc.rpt   \
(must be 0: every pin has LVCMOS33)"
    puts "DRC UCIO-1:        $ucio times in drc.rpt   \
(must be 0: every port has a pin)"
    puts "TIMING-18:         [regexp -all -line -- {^TIMING-18#} $method]   \
(31 on 2 Dec, the false paths should remove them)"
    puts "ASYNC_REG cells:   $marked   (must be 6)"
    puts "Reports: $rpt"
    puts "Next: gcsg_bit"

    # Every line above with "must be" is checked for the table
    set problems {}
    gcsg_want problems errors $errors 0
    gcsg_want problems "critical warnings" $critical 0
    gcsg_slack problems WNS $wns
    gcsg_slack problems WHS $whs
    gcsg_want problems "Register as Latch" $reglatch 0
    gcsg_want problems "latch cells" $latches 0
    gcsg_want problems "DRC NSTD-1" $nstd 0
    gcsg_want problems "DRC UCIO-1" $ucio 0
    gcsg_want problems "ASYNC_REG cells" $marked 6
    gcsg_result impl $problems err $errors crit $critical \
        latch $latches lut $luts ff $ffs wns $wns whs $whs
}

#------------------------------------------------------------------------------
# Bitstream
#------------------------------------------------------------------------------

proc gcsg_bit {} {
    global gcsg
    set rundir [file join $gcsg(proj) $gcsg(name).runs impl_1]

    if {[catch {launch_runs impl_1 -to_step write_bitstream \
            -jobs $gcsg(jobs)} message]} {
        puts $message
    }
    catch {wait_on_run impl_1}
    gcsg_keep [file join $rundir runme.log] logs impl_runme.log
    set text [gcsg_read [file join $rundir runme.log]]
    set errors [gcsg_lines $text {ERROR:}]
    set critical [gcsg_lines $text {CRITICAL WARNING:}]

    puts ""
    puts "---------------- bitstream ----------------"
    puts "Status: [get_property STATUS [get_runs impl_1]]"
    set bits [glob -nocomplain -directory $rundir -- *.bit]
    set problems {}
    if {[llength $bits] == 0} {
        puts "No .bit file. Read the log:"
        puts "  [file join $gcsg(out) logs impl_runme.log]"
        lappend problems "no .bit file"
    } else {
        foreach path $bits {
            gcsg_keep $path bitstream [file tail $path]
            puts "Written: [file join $gcsg(out) bitstream [file tail $path]]"
        }
    }
    puts "Next: zip the folder $gcsg(out) and take it home"

    gcsg_want problems errors $errors 0
    gcsg_want problems "critical warnings" $critical 0
    gcsg_result bit $problems err $errors crit $critical
}

#------------------------------------------------------------------------------
# Export: checks that the folder holds what goes home
#------------------------------------------------------------------------------

# Number of files in a folder and in all folders below it
proc gcsg_count {dir} {
    set count [llength [glob -nocomplain -types f -directory $dir -- *]]
    foreach sub [glob -nocomplain -types d -directory $dir -- *] {
        incr count [gcsg_count $sub]
    }
    return $count
}

proc gcsg_export {} {
    global gcsg
    set problems {}
    set need [list RUN_INFO.txt SIM_SUMMARY.txt constr/gcsg.xdc \
        logs/synth_runme.log logs/impl_runme.log \
        reports/timing_summary.rpt reports/utilization.rpt \
        bitstream/$gcsg(top).bit]
    puts ""
    puts "---------------- export ----------------"
    foreach name $need {
        if {[file exists [file join $gcsg(out) $name]]} {
            puts "  there:   $name"
        } else {
            puts "  MISSING: $name"
            lappend problems "missing $name"
        }
    }
    puts "Files:  [gcsg_count $gcsg(out)] in $gcsg(out)"
    puts "Next: zip the folder $gcsg(out) and take it home"
    gcsg_result export $problems
}

#------------------------------------------------------------------------------
# Whole run: the steps one after the other and one table at the end
#------------------------------------------------------------------------------

# Prints the table of the set-up and the given steps and writes it to
# SUMMARY.txt in the export folder. The last line is the result.
proc gcsg_table {steps line} {
    global gcsg gcsg_res
    set form "%-7s %-7s %6s %4s %5s %6s %5s %5s %7s %7s"
    set rows [list "Vivado $gcsg(version), $gcsg(os)" ""]
    lappend rows [format $form step result checks err crit latch \
        LUT FF WNS WHS]
    lappend rows [string repeat "-" 68]
    foreach step [concat setup $steps] {
        set state "NOT RUN"
        if {[info exists gcsg_res($step,state)]} {
            set state $gcsg_res($step,state)
        }
        set values {}
        foreach column {checks err crit latch lut ff wns whs} {
            if {[info exists gcsg_res($step,$column)]} {
                lappend values $gcsg_res($step,$column)
            } else {
                lappend values "-"
            }
        }
        lappend rows [eval [list format $form $step $state] $values]
    }
    lappend rows "" $line
    set text [join $rows "\n"]
    puts ""
    puts $text
    gcsg_write [file join $gcsg(out) SUMMARY.txt] $text
}

# Runs the steps in the given order and stops at the first one that
# fails. Gives "" when all pass, else one line with the step and why.
proc gcsg_run {steps} {
    global gcsg_res
    foreach step $steps {
        array unset gcsg_res $step,*
    }
    set line ""
    if {$gcsg_res(setup,state) ne "PASS"} {
        set line "FAIL in step setup: $gcsg_res(setup,why)"
    } else {
        foreach step $steps {
            # A Tcl error in a step is a FAIL of that step, not the end
            if {[catch {gcsg_$step} message]} {
                set message [lindex [split $message "\n"] 0]
                gcsg_result $step [list "Tcl error: $message"]
            }
            if {$gcsg_res($step,state) ne "PASS"} {
                set line "FAIL in step $step: $gcsg_res($step,why)"
                break
            }
        }
    }
    if {$line eq ""} {
        gcsg_table $steps "PASS: [join $steps {, }]"
    } else {
        gcsg_table $steps $line
    }
    return $line
}

# All steps from the Tcl Console, the same as -tclargs all
proc gcsg_all {} {
    global gcsg
    gcsg_run $gcsg(steps)
    return
}

#------------------------------------------------------------------------------
# Pictures for the repo: needs the Vivado window
#------------------------------------------------------------------------------

# Ran in the window on 5 Dec: synth_design -rtl, show_schematic,
# write_schematic as SVG; open_run impl_1 ran in gcsg_impl.
# UNTESTED: report_timing_summary -name. write_schematic -format svg
# may not be in an older Vivado, so PDF is tried when SVG fails.
proc gcsg_pics {} {
    global gcsg
    if {[gcsg_mode] ne "gui"} {
        puts "gcsg_pics needs the Vivado window: vivado -mode gui, then\
source this file and type gcsg_pics"
        return
    }
    set dir [file join $gcsg(out) pics]
    file mkdir $dir

    # Schematic of the elaborated design: each block of gcsg_top_e is
    # one box
    if {[llength [get_designs -quiet rtl_1]] > 0} {
        current_design rtl_1
    } else {
        synth_design -rtl -name rtl_1
    }
    show_schematic -name gcsg_blocks [get_cells]
    set written ""
    foreach form {svg pdf} {
        set file [file join $dir gcsg_top_schematic.$form]
        if {[catch {write_schematic -force -format $form \
                -name gcsg_blocks $file} message]} {
            puts "  schematic as $form failed: $message"
        } else {
            set written $file
            break
        }
    }
    if {$written eq ""} {
        puts "No schematic file: take a screenshot of the schematic tab"
        puts "  as [file join $dir gcsg_top_schematic.png]"
    } else {
        puts "Written: $written"
    }

    # Implemented design: the window shows its Device view
    if {[get_property PROGRESS [get_runs impl_1]] ne "100%"} {
        puts "No implemented design: type gcsg_impl, then gcsg_pics again"
        return
    }
    if {[llength [get_designs -quiet impl_1]] > 0} {
        current_design impl_1
    } else {
        open_run impl_1
    }
    catch {report_timing_summary -name gcsg_timing}

    puts ""
    puts "---------------- pictures ----------------"
    puts "Take these screenshots by hand and save them in $dir"
    puts "  device_view.png      tab Device of the implemented design"
    puts "                       (if it is not shown: Window > Device)"
    puts "  timing_summary.png   tab gcsg_timing, Design Timing Summary"
    puts "  wave_gcsg_top.png    tb_gcsg_top, test T5: the command R00 CR"
    puts "                       on pc_line_s (23.5 ms to 25.6 ms) and the"
    puts "                       reply R0047 CR LF on fpga_line_s (25.6 ms"
    puts "                       to 29.2 ms). Zoom to 23.4 ms ... 29.3 ms."
    puts "                       To start it, type:"
    puts "    set_property top tb_gcsg_top_e \[get_filesets sim_1\]"
    puts "    launch_simulation"
}

#------------------------------------------------------------------------------
# Board: loads the bitstream into the ZYBO over JTAG, never part of all
#------------------------------------------------------------------------------

# UNTESTED: every hardware command here. open_hw_manager is the name
# since Vivado 2020; open_hw is the older name and is tried after it.
proc gcsg_jtag {bit} {
    if {[catch {open_hw_manager}]} {
        catch {open_hw}
    }
    if {[llength [get_hw_servers -quiet]] == 0} {
        connect_hw_server
    }
    catch {open_hw_target} message
    set devices [get_hw_devices -quiet xc7z010*]
    if {[llength $devices] == 0} {
        error "no xc7z010 on JTAG ($message): board on, USB in PROG/UART?"
    }
    set device [lindex $devices 0]
    current_hw_device $device
    set_property PROGRAM.FILE $bit $device
    program_hw_devices $device
    catch {refresh_hw_device $device}
    return $device
}

# The Tcl Console of the window has no input for gets, so there the
# answer is a second call: gcsg_program yes. In -mode tcl or batch it
# waits for the answer on the keyboard.
proc gcsg_program {{answer ""}} {
    global gcsg
    puts "Sensor wire on JD only after the level is measured"
    set mode [gcsg_mode]
    if {$mode eq "tcl" || $mode eq "batch"} {
        puts -nonewline "Type yes to go on: "
        flush stdout
        if {[gets stdin answer] < 0} {
            set answer ""
        }
    } elseif {![info exists gcsg(warned)]} {
        # The warning must be on the screen before the yes counts
        set gcsg(warned) 1
        puts "To go on, type: gcsg_program yes"
        gcsg_result program [list "waits for: gcsg_program yes"]
        return
    }
    unset -nocomplain gcsg(warned)
    if {[string trim $answer] ne "yes"} {
        puts "Not programmed."
        gcsg_result program [list "not programmed, the answer was not yes"]
        return
    }

    set bits [glob -nocomplain -directory \
        [file join $gcsg(out) bitstream] -- *.bit]
    if {[llength $bits] == 0} {
        set bits [glob -nocomplain -directory \
            [file join $gcsg(proj) $gcsg(name).runs impl_1] -- *.bit]
    }
    if {[llength $bits] == 0} {
        puts "No .bit file: run gcsg_bit first."
        gcsg_result program [list "no .bit file"]
        return
    }
    set bit [lindex $bits 0]
    puts "Bitstream: $bit"
    if {[catch {gcsg_jtag $bit} message]} {
        puts "Programming failed: $message"
        gcsg_result program [list "programming failed: $message"]
        return
    }
    puts "Programmed: $message"
    gcsg_result program {}
}

#------------------------------------------------------------------------------
# Set-up: runs when this file is sourced
#------------------------------------------------------------------------------

proc gcsg_setup {} {
    global gcsg

    puts "Vivado $gcsg(version), mode [gcsg_mode], $gcsg(os)"
    if {[string first " " $gcsg(root)] >= 0} {
        puts "Note: the path has a space: $gcsg(root)"
        puts "This file works with it. If a Vivado tool fails on it, move"
        puts "the folder to a path without a space, e.g. C:/gcsg"
    }

    # Own files and the blocks of the teammates as they were delivered.
    # The testbenches of the teammates stay out: no tb_*.vhd of the UART,
    # no folder tb/ of the DataPath and the Registers.
    set gcsg(src) [gcsg_files [file join $gcsg(root) src] *.vhd]
    foreach path [gcsg_files [file join $gcsg(root) blocks uart] *.vhd] {
        if {![string match tb_* [file tail $path]]} {
            lappend gcsg(src) $path
        }
    }
    set gcsg(src) [concat $gcsg(src) \
        [gcsg_files [file join $gcsg(root) blocks datapath src] *.vhdl] \
        [gcsg_files [file join $gcsg(root) blocks registers src] *.vhd]]
    set gcsg(tb) [gcsg_files [file join $gcsg(root) tb] tb_*.vhd]
    set gcsg(xdc) [file join $gcsg(root) constr gcsg.xdc]

    if {[llength $gcsg(src)] != $gcsg(src_count) ||
        [llength $gcsg(tb)] != $gcsg(tb_count) ||
        ![file exists $gcsg(xdc)]} {
        puts "STOP: the folder does not hold what the zip must hold."
        puts "  src/ and blocks/: [llength $gcsg(src)]  (must be\
$gcsg(src_count))"
        puts "  tb/tb_*.vhd:     [llength $gcsg(tb)]  (must be\
$gcsg(tb_count))"
        puts "  constr/gcsg.xdc: [file exists $gcsg(xdc)]  (must be 1)"
        gcsg_result setup [list "files: src [llength $gcsg(src)] of\
$gcsg(src_count), tb [llength $gcsg(tb)] of $gcsg(tb_count),\
xdc [file exists $gcsg(xdc)] of 1"]
        return
    }

    set gcsg(xpr) [file join $gcsg(proj) $gcsg(name).xpr]
    if {[llength [get_projects -quiet]] > 0} {
        set here [file normalize [get_property DIRECTORY [current_project]]]
        if {$here ne $gcsg(proj)} {
            puts "STOP: another project is open: $here"
            puts "Type close_project, then source this file again."
            gcsg_result setup [list "another project is open: $here"]
            return
        }
        puts "The project is open already, it is used as it is."
    } elseif {[file exists $gcsg(xpr)]} {
        open_project $gcsg(xpr)
        puts "The project was there already, it is opened as it is."
    } else {
        create_project $gcsg(name) $gcsg(proj) -part $gcsg(part)
        set_property target_language VHDL [current_project]
        set_property simulator_language VHDL [current_project]
        # Design files to Design Sources, testbenches to Simulation Sources
        add_files -norecurse -fileset sources_1 $gcsg(src)
        add_files -norecurse -fileset sim_1 $gcsg(tb)
        add_files -norecurse -fileset constrs_1 $gcsg(xdc)
        set_property top $gcsg(top) [get_filesets sources_1]
        # Every testbench stops its own clock, so a run goes to the end
        set_property -name {xsim.simulate.runtime} -value {-all} \
            -objects [get_filesets sim_1]
        update_compile_order -fileset sources_1
        update_compile_order -fileset sim_1
    }

    set gcsg(note) [list \
        "GCSG run, [clock format [clock seconds] -format {%Y-%m-%d %H:%M}]" \
        "Vivado $gcsg(version), part $gcsg(part), top $gcsg(top)" \
        "Operating system $gcsg(os)" \
        "Folder $gcsg(root)" \
        "[llength $gcsg(src)] design files, [llength $gcsg(tb)] testbenches,\
1 constraint file"]
    gcsg_write [file join $gcsg(out) RUN_INFO.txt] [join $gcsg(note) "\n"]
    gcsg_keep $gcsg(xdc) constr gcsg.xdc
    gcsg_result setup {}
}

# Ends a failed run from -tclargs: exit code 1 in batch mode. With the
# window or in -mode tcl Vivado stays open. UNTESTED: exit 1 in Vivado.
proc gcsg_stop {line} {
    switch -- [gcsg_mode] {
        batch {
            exit 1
        }
        gui -
        tcl {
        }
        default {
            error $line
        }
    }
}

# Version (version -short is in every Vivado) and operating system
if {[catch {version -short} gcsg(version)]} {
    set gcsg(version) "?"
}
set gcsg(os) [gcsg_os]

# The arguments of -tclargs count once: sourcing this file again in the
# Tcl Console must not start the run again
set gcsg(arg) ""
if {[info exists ::argv]} {
    set gcsg(arg) $::argv
    set ::argv {}
    set ::argc 0
}

array unset gcsg_res
gcsg_setup
set gcsg(fail) ""

switch -- $gcsg(arg) {
    "" {
        if {$gcsg_res(setup,state) ne "PASS"} {
            set gcsg(fail) "FAIL in step setup: $gcsg_res(setup,why)"
            puts $gcsg(fail)
        } else {
            puts ""
            puts "GCSG project ready: [llength $gcsg(src)] design files,\
[llength $gcsg(tb)] testbenches, 1 constraint file."
            puts "Type these, one after the other:"
            puts "  gcsg_sim     all 14 testbenches"
            puts "  gcsg_synth   synthesis"
            puts "  gcsg_impl    implementation and the reports"
            puts "  gcsg_bit     bitstream"
            puts "or all of them and the table: gcsg_all"
            puts "Pictures (window only): gcsg_pics"
            puts "Board in the lab:       gcsg_program"
        }
    }
    all {
        set gcsg(fail) [gcsg_run $gcsg(steps)]
    }
    sim -
    synth -
    impl -
    bit {
        set gcsg(fail) [gcsg_run $gcsg(arg)]
    }
    pics -
    program {
        if {$gcsg_res(setup,state) ne "PASS"} {
            set gcsg(fail) "FAIL in step setup: $gcsg_res(setup,why)"
            puts $gcsg(fail)
        } else {
            gcsg_$gcsg(arg)
            if {[info exists gcsg_res(program,state)] &&
                $gcsg_res(program,state) ne "PASS"} {
                set gcsg(fail) "FAIL in step program:\
$gcsg_res(program,why)"
            }
        }
    }
    default {
        set gcsg(fail) "FAIL: unknown argument \"$gcsg(arg)\", use one of:\
all sim synth impl bit pics program"
        puts $gcsg(fail)
    }
}

if {$gcsg(fail) ne ""} {
    gcsg_stop $gcsg(fail)
}
