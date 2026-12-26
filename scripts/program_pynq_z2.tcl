# ==============================================================================
# program_pynq_z2.tcl
# Connects to Vivado Hardware Manager, detects the PYNQ-Z2 (xc7z020_1),
# and programs spi_pynq_z2_top.bit if it exists.
# ==============================================================================

set script_dir [file dirname [file normalize [info script]]]
set proj_dir   [file dirname $script_dir]
set bit_file   [file join $proj_dir "spi_pynq_z2_top.bit"]

open_hw_manager
connect_hw_server -allow_non_jtag
open_hw_target

set devs [get_hw_devices]
puts "=================================================================="
puts "Detected JTAG devices: $devs"
puts "=================================================================="

set zynq_dev [get_hw_devices -quiet *xc7z020*]
if {[llength $zynq_dev] == 0} {
    puts "ERROR: No xc7z020 (PYNQ-Z2) device found on JTAG chain."
    close_hw_target
    disconnect_hw_server
    close_hw_manager
    exit 1
}

set target_dev [lindex $zynq_dev 0]
current_hw_device $target_dev
refresh_hw_device -update_hw_probes false $target_dev

if {![file exists $bit_file]} {
    puts "INFO: Bitstream not found yet at: $bit_file"
    puts "INFO: Install Zynq-7000 device files in Vivado 2025.2 and run scripts/fix_and_build_pynq_z2.tcl first."
    close_hw_target
    disconnect_hw_server
    close_hw_manager
    exit 2
}

set_property PROGRAM.FILE $bit_file $target_dev
puts "Programming $target_dev with $bit_file ..."
program_hw_devices $target_dev
puts "SUCCESS: PYNQ-Z2 programmed with spi_pynq_z2_top.bit!"

close_hw_target
disconnect_hw_server
close_hw_manager
