# ============================================================================
# Vivado TCL Synthesis, P&R, Timing & CDC Signoff Script for phy_rx_cdc_top
# Target Device: Xilinx Zynq-7000 (xc7z020clg484-1)
# ============================================================================

file mkdir results/fpga

read_verilog rtl/comma_aligner.v
read_verilog rtl/async_elastic_fifo.v
read_verilog rtl/decoder_10b8b.v
read_verilog rtl/descrambler_byte.v
read_verilog rtl/phy_rx_cdc_top.v

read_xdc constraints/phy_cdc.xdc

synth_design -top phy_rx_cdc_top -part xc7z020clg484-1
opt_design
place_design
route_design

report_utilization    -file results/fpga/cdc_impl_utilization.txt
report_timing_summary -file results/fpga/cdc_timing_summary.txt
report_cdc -details   -file results/fpga/cdc_report.txt
report_drc            -file results/fpga/cdc_drc_report.txt
