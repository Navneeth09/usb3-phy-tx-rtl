# ============================================================================
# Vivado TCL Script: Open RTL Schematic Viewer in Vivado GUI
# Usage: C:\Xilinx\Vivado\2024.2\bin\vivado.bat -mode gui -source scripts/open_vivado_schematics.tcl
# ============================================================================

file mkdir results/figures/schematics

# Create Vivado schematic project
create_project -force vivado_schematics ./vivado_schematics -part xc7z020clg484-1

# Add all Verilog RTL source files
add_files rtl/scrambler_byte.v
add_files rtl/encoder_8b10b.v
add_files rtl/phy_tx_top.v
add_files rtl/decoder_10b8b.v
add_files rtl/descrambler_byte.v
add_files rtl/phy_rx_top.v
add_files rtl/zedboard_phy_top.v

update_compile_order -fileset sources_1

# Elaborate RTL Design to view Schematic interactively
open_rtl_design -top zedboard_phy_top
