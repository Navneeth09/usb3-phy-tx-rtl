# ============================================================================
# Vivado TCL Script: Export RTL Schematics directly from Verilog Sources
# ============================================================================

file mkdir results/figures/schematics

read_verilog rtl/scrambler_byte.v
read_verilog rtl/encoder_8b10b.v
read_verilog rtl/phy_tx_top.v
read_verilog rtl/decoder_10b8b.v
read_verilog rtl/descrambler_byte.v
read_verilog rtl/phy_rx_top.v
read_verilog rtl/zedboard_phy_top.v

# 1. Decoder 10b8b Schematic
open_rtl_design -top decoder_10b8b
write_schematic -format pdf -force results/figures/schematics/decoder_10b8b.pdf
close_design

# 2. Descrambler Byte Schematic
open_rtl_design -top descrambler_byte
write_schematic -format pdf -force results/figures/schematics/descrambler_byte.pdf
close_design

# 3. PHY RX Top Schematic
open_rtl_design -top phy_rx_top
write_schematic -format pdf -force results/figures/schematics/phy_rx_top.pdf
close_design

# 4. ZedBoard Top Wrapper Schematic
open_rtl_design -top zedboard_phy_top
write_schematic -format pdf -force results/figures/schematics/zedboard_phy_top.pdf
close_design
