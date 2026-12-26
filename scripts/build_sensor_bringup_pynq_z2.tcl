# ==============================================================================
# build_sensor_bringup_pynq_z2.tcl
# Reproducible Vivado 2025.2 script to synthesize, implement, and generate the
# bitstream for spi_sensor_bringup_top (Elechouse PN532 V3 NFC + BMP280 bring-up)
# on Digilent PYNQ-Z2 (xc7z020clg400-1).
# ==============================================================================

set script_dir [file dirname [file normalize [info script]]]
set proj_dir   [file dirname $script_dir]
set rpt_dir    [file join $proj_dir "reports_bringup"]
set build_dir  [file join $proj_dir "build_bringup"]

file mkdir $rpt_dir
file mkdir $build_dir

set target_part "xc7z020clg400-1"

create_project -in_memory -part $target_part

read_verilog -sv [list \
    [file join $proj_dir "rtl/common/spi_pkg.sv"] \
    [file join $proj_dir "rtl/master/spi_clock_gen.sv"] \
    [file join $proj_dir "rtl/master/spi_bit_counter.sv"] \
    [file join $proj_dir "rtl/master/spi_tx_shift.sv"] \
    [file join $proj_dir "rtl/master/spi_rx_shift.sv"] \
    [file join $proj_dir "rtl/master/spi_cs_ctrl.sv"] \
    [file join $proj_dir "rtl/master/spi_master_fsm.sv"] \
    [file join $proj_dir "rtl/master/spi_perf_counters.sv"] \
    [file join $proj_dir "rtl/master/spi_master.sv"] \
    [file join $proj_dir "rtl/master/spi_master_top.sv"] \
    [file join $proj_dir "rtl/board/spi_sensor_bringup_top.sv"] \
]

read_xdc [file join $proj_dir "constraints/pynq_z2/pynq_z2_pins.xdc"]

synth_design -top spi_sensor_bringup_top -part $target_part
report_utilization    -file [file join $rpt_dir "synth_utilization.rpt"]
report_timing_summary -file [file join $rpt_dir "synth_timing_summary.rpt"]

opt_design
place_design
route_design

report_io             -file [file join $rpt_dir "impl_io.rpt"]
report_clocks         -file [file join $rpt_dir "impl_clocks.rpt"]
report_timing_summary -file [file join $rpt_dir "impl_timing_summary.rpt"]
report_utilization    -file [file join $rpt_dir "impl_utilization.rpt"]
report_drc            -file [file join $rpt_dir "impl_drc.rpt"]
check_timing -verbose -file [file join $rpt_dir "impl_check_timing.rpt"]

set bit_dst [file join $proj_dir "spi_sensor_bringup_top.bit"]
write_bitstream -force $bit_dst

puts "=================================================================="
puts "SUCCESS: Bitstream generated at $bit_dst"
puts "Reports written to $rpt_dir"
puts "=================================================================="
