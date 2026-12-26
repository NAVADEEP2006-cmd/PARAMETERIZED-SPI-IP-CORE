# ==============================================================================
# fix_and_build_pynq_z2.tcl
# Reproducible Vivado 2025.2 script to configure, validate, synthesize,
# implement, analyze, and generate the bitstream for SPI_IP on TUL PYNQ-Z2
# (xc7z020clg400-1), top module: spi_pynq_z2_top.
# ==============================================================================

set script_dir [file dirname [file normalize [info script]]]
set proj_dir   [file dirname $script_dir]
set xpr_file   [file join $proj_dir "SPI_IP.xpr"]
set rpt_dir    [file join $proj_dir "reports"]

file mkdir $rpt_dir

puts "=================================================================="
puts "Opening project: $xpr_file"
puts "=================================================================="
open_project $xpr_file

# ------------------------------------------------------------------------------
# 1. Set exact target FPGA part for TUL PYNQ-Z2 (Zynq-7000 CLG400 -1)
# ------------------------------------------------------------------------------
set target_part "xc7z020clg400-1"
set_property part $target_part [current_project]
set_property board_part "" [current_project]

# Ensure synth_1 and impl_1 also target xc7z020clg400-1
set_property part $target_part [get_runs synth_1]
set_property part $target_part [get_runs impl_1]

# ------------------------------------------------------------------------------
# 2. Clear stale Artix-7 incremental synthesis checkpoint (spi_pad_wrapper.dcp)
# ------------------------------------------------------------------------------
set_property auto_incremental_checkpoint 0 [get_runs synth_1]
catch { reset_property incremental_checkpoint [get_runs synth_1] }

# Remove stale spi_pad_wrapper.dcp from utils_1 if present (keeps file on disk)
set stale_dcp [get_files -quiet -of_objects [get_filesets utils_1] "*spi_pad_wrapper.dcp"]
if {[llength $stale_dcp] > 0} {
    puts "Removing stale checkpoint from utils_1: $stale_dcp"
    remove_files -fileset utils_1 $stale_dcp
}

# ------------------------------------------------------------------------------
# 3. Configure sources_1 and top-level module: spi_pynq_z2_top
# ------------------------------------------------------------------------------
# Make sure spi_pynq_z2_top.sv is enabled for synthesis/implementation/simulation
set board_top_file [get_files -quiet -of_objects [get_filesets sources_1] "*spi_pynq_z2_top.sv"]
if {[llength $board_top_file] > 0} {
    set_property is_enabled true $board_top_file
    set_property used_in {synthesis implementation simulation} $board_top_file
}

# Exclude simulation-only verification driver (uses 'mailbox') from synthesis/implementation
set drv_file [get_files -quiet -of_objects [get_filesets sources_1] "*spi_driver.sv"]
if {[llength $drv_file] > 0} {
    puts "Marking simulation-only file excluded from synthesis/implementation: $drv_file"
    set_property used_in {simulation} $drv_file
}

# Disable automatic top selection and explicitly set spi_pynq_z2_top
set_property source_mgmt_mode DisplayOnly [current_project]
set_property top spi_pynq_z2_top [get_filesets sources_1]
set_property top_auto_set false [get_filesets sources_1]
# Set tb_spi_pynq_z2_top as simulation top
set_property top tb_spi_pynq_z2_top [get_filesets sim_1]
set_property top_auto_set false [get_filesets sim_1]
set tb_file [get_files -quiet -of_objects [get_filesets sim_1] "*tb_spi_pynq_z2_top.sv"]
if {[llength $tb_file] > 0} {
    set_property is_enabled true $tb_file
}

# Re-evaluate compile order cleanly
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1

# ------------------------------------------------------------------------------
# 4. Configure constraints: enable pynq_z2_pins.xdc, disable OOC pynq_z2_timing.xdc
# ------------------------------------------------------------------------------
set ooc_xdc [get_files -quiet -of_objects [get_filesets constrs_1] "*pynq_z2_timing.xdc"]
if {[llength $ooc_xdc] > 0} {
    puts "Disabling OOC constraint file for full-board build: $ooc_xdc"
    set_property is_enabled false $ooc_xdc
}

set pin_xdc [get_files -quiet -of_objects [get_filesets constrs_1] "*pynq_z2_pins.xdc"]
if {[llength $pin_xdc] > 0} {
    puts "Enabling PYNQ-Z2 physical constraints: $pin_xdc"
    set_property is_enabled true $pin_xdc
    set_property used_in {synthesis implementation} $pin_xdc
}

# Save updated project configuration
puts "Saving updated project..."
catch { reset_run synth_1 }
catch { reset_run impl_1 }

# ------------------------------------------------------------------------------
# 5. Run Synthesis
# ------------------------------------------------------------------------------
puts "=================================================================="
puts "Running Synthesis (synth_1) for spi_pynq_z2_top on $target_part"
puts "=================================================================="
launch_runs synth_1 -jobs 4
wait_on_run synth_1

set synth_status [get_property STATUS [get_runs synth_1]]
set synth_prog   [get_property PROGRESS [get_runs synth_1]]
puts "synth_1 STATUS=$synth_status PROGRESS=$synth_prog"
if {$synth_prog ne "100%"} {
    puts "ERROR: Synthesis did not complete successfully!"
    close_project
    exit 1
}

open_run synth_1
report_utilization -file [file join $rpt_dir "synth_utilization.rpt"]
report_timing_summary -file [file join $rpt_dir "synth_timing_summary.rpt"]
close_design

# ------------------------------------------------------------------------------
# 6. Run Implementation through write_bitstream
# ------------------------------------------------------------------------------
puts "=================================================================="
puts "Running Implementation + Bitstream (impl_1)"
puts "=================================================================="
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1

set impl_status [get_property STATUS [get_runs impl_1]]
set impl_prog   [get_property PROGRESS [get_runs impl_1]]
puts "impl_1 STATUS=$impl_status PROGRESS=$impl_prog"
if {$impl_prog ne "100%"} {
    puts "ERROR: Implementation / Bitstream did not complete successfully!"
    close_project
    exit 1
}

# ------------------------------------------------------------------------------
# 7. Open Implemented Design & Generate Reports
# ------------------------------------------------------------------------------
open_run impl_1
report_io             -file [file join $rpt_dir "impl_io.rpt"]
report_clocks         -file [file join $rpt_dir "impl_clocks.rpt"]
report_timing_summary -file [file join $rpt_dir "impl_timing_summary.rpt"]
report_utilization    -file [file join $rpt_dir "impl_utilization.rpt"]
report_drc            -file [file join $rpt_dir "impl_drc.rpt"]
check_timing -verbose -file [file join $rpt_dir "impl_check_timing.rpt"]

set bit_src [file join $proj_dir "SPI_IP.runs" "impl_1" "spi_pynq_z2_top.bit"]
if {[file exists $bit_src]} {
    set bit_dst [file join $proj_dir "spi_pynq_z2_top.bit"]
    file copy -force $bit_src $bit_dst
    puts "SUCCESS: Bitstream copied to $bit_dst"
} else {
    puts "WARNING: Expected bitstream not found at $bit_src"
}

close_design
close_project
puts "=================================================================="
puts "ALL DONE - Reports written to $rpt_dir"
puts "=================================================================="
