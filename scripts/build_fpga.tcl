# ============================================================================
# Vivado TCL Build Script for USB 3.0 Digital PHY FPGA Implementation
# Target Device: Xilinx Zynq-7000 (xc7z020clg484-1 / Avnet ZedBoard)
# ============================================================================

# Create output directories
file mkdir results/fpga

# 1. Read RTL Source Files
read_verilog rtl/scrambler_byte.v
read_verilog rtl/encoder_8b10b.v
read_verilog rtl/phy_tx_top.v
read_verilog rtl/decoder_10b8b.v
read_verilog rtl/descrambler_byte.v
read_verilog rtl/phy_rx_top.v
read_verilog rtl/zedboard_phy_top.v

# 2. Read XDC Constraint File
read_xdc constraints/zedboard_phy.xdc

# 3. Run Vivado Synthesis
synth_design -top zedboard_phy_top -part xc7z020clg484-1
report_utilization -file results/fpga/synth_utilization.txt

# 4. Run Logic Optimization
opt_design

# 5. Run FPGA Placement
place_design

# 6. Run FPGA Routing
route_design

# 7. Generate Post-Implementation Reports
report_utilization -file results/fpga/impl_utilization.txt
report_timing_summary -file results/fpga/timing_summary.txt
report_drc -file results/fpga/drc_report.txt
report_power -file results/fpga/power_report.txt

# 8. Generate Bitstream
write_bitstream -force results/fpga/zedboard_phy_top.bit
