# ============================================================================
# Vivado GUI Automation Script: Export Real RTL & Synthesized Schematics
# ============================================================================

file mkdir results/schematics/tx
file mkdir results/schematics/rx
file mkdir results/schematics/system
file mkdir results/schematics/fpga

create_project -force phy_schematics ./phy_schematics -part xc7z020clg484-1

add_files rtl/scrambler_byte.v
add_files rtl/encoder_8b10b.v
add_files rtl/phy_tx_top.v
add_files rtl/decoder_10b8b.v
add_files rtl/descrambler_byte.v
add_files rtl/phy_rx_top.v
add_files rtl/zedboard_phy_top.v

update_compile_order -fileset sources_1

# ----------------------------------------------------------------------------
# 1. TX Datapath Real RTL Schematics
# ----------------------------------------------------------------------------
synth_design -top encoder_8b10b -part xc7z020clg484-1 -rtl
write_schematic -format pdf -force results/schematics/tx/encoder_8b10b_rtl.pdf
write_schematic -format svg -force results/schematics/tx/encoder_8b10b_rtl.svg
close_design

synth_design -top scrambler_byte -part xc7z020clg484-1 -rtl
write_schematic -format pdf -force results/schematics/tx/scrambler_byte_rtl.pdf
write_schematic -format svg -force results/schematics/tx/scrambler_byte_rtl.svg
close_design

synth_design -top phy_tx_top -part xc7z020clg484-1 -rtl
write_schematic -format pdf -force results/schematics/tx/phy_tx_top_rtl.pdf
write_schematic -format svg -force results/schematics/tx/phy_tx_top_rtl.svg
close_design

# ----------------------------------------------------------------------------
# 2. RX Datapath Real RTL Schematics
# ----------------------------------------------------------------------------
synth_design -top decoder_10b8b -part xc7z020clg484-1 -rtl
write_schematic -format pdf -force results/schematics/rx/decoder_10b8b_rtl.pdf
write_schematic -format svg -force results/schematics/rx/decoder_10b8b_rtl.svg
close_design

synth_design -top descrambler_byte -part xc7z020clg484-1 -rtl
write_schematic -format pdf -force results/schematics/rx/descrambler_byte_rtl.pdf
write_schematic -format svg -force results/schematics/rx/descrambler_byte_rtl.svg
close_design

synth_design -top phy_rx_top -part xc7z020clg484-1 -rtl
write_schematic -format pdf -force results/schematics/rx/phy_rx_top_rtl.pdf
write_schematic -format svg -force results/schematics/rx/phy_rx_top_rtl.svg
close_design

# ----------------------------------------------------------------------------
# 3. FPGA & System Top-Level Real RTL Schematics
# ----------------------------------------------------------------------------
synth_design -top zedboard_phy_top -part xc7z020clg484-1 -rtl
write_schematic -format pdf -force results/schematics/fpga/zedboard_phy_top_rtl.pdf
write_schematic -format svg -force results/schematics/fpga/zedboard_phy_top_rtl.svg
write_schematic -format pdf -force results/schematics/system/tx_rx_loopback_rtl.pdf
write_schematic -format svg -force results/schematics/system/tx_rx_loopback_rtl.svg
close_design

# ----------------------------------------------------------------------------
# 4. Post-Synthesis Real Schematics
# ----------------------------------------------------------------------------
synth_design -top decoder_10b8b -part xc7z020clg484-1
write_schematic -format pdf -force results/schematics/rx/decoder_10b8b_synth.pdf
write_schematic -format svg -force results/schematics/rx/decoder_10b8b_synth.svg
close_design

synth_design -top descrambler_byte -part xc7z020clg484-1
write_schematic -format pdf -force results/schematics/rx/descrambler_byte_synth.pdf
write_schematic -format svg -force results/schematics/rx/descrambler_byte_synth.svg
close_design

synth_design -top phy_rx_top -part xc7z020clg484-1
write_schematic -format pdf -force results/schematics/rx/phy_rx_top_synth.pdf
write_schematic -format svg -force results/schematics/rx/phy_rx_top_synth.svg
close_design

synth_design -top zedboard_phy_top -part xc7z020clg484-1
write_schematic -format pdf -force results/schematics/fpga/zedboard_phy_top_synth.pdf
write_schematic -format svg -force results/schematics/fpga/zedboard_phy_top_synth.svg
close_design

exit
