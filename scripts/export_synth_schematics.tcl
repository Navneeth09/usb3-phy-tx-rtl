# Export Post-Synthesis Schematics from Vivado GUI
file mkdir results/schematics/rx
file mkdir results/schematics/fpga

create_project -force phy_synth_schem ./phy_synth_schem -part xc7z020clg484-1

add_files rtl/scrambler_byte.v
add_files rtl/encoder_8b10b.v
add_files rtl/phy_tx_top.v
add_files rtl/decoder_10b8b.v
add_files rtl/descrambler_byte.v
add_files rtl/phy_rx_top.v
add_files rtl/zedboard_phy_top.v

update_compile_order -fileset sources_1

# Post-Synthesis Schematic 1: decoder_10b8b
synth_design -top decoder_10b8b -part xc7z020clg484-1
write_schematic -format pdf -force results/schematics/rx/decoder_10b8b_synth.pdf
write_schematic -format svg -force results/schematics/rx/decoder_10b8b_synth.svg
close_design

# Post-Synthesis Schematic 2: descrambler_byte
synth_design -top descrambler_byte -part xc7z020clg484-1
write_schematic -format pdf -force results/schematics/rx/descrambler_byte_synth.pdf
write_schematic -format svg -force results/schematics/rx/descrambler_byte_synth.svg
close_design

# Post-Synthesis Schematic 3: phy_rx_top
synth_design -top phy_rx_top -part xc7z020clg484-1
write_schematic -format pdf -force results/schematics/rx/phy_rx_top_synth.pdf
write_schematic -format svg -force results/schematics/rx/phy_rx_top_synth.svg
close_design

# Post-Synthesis Schematic 4: zedboard_phy_top
synth_design -top zedboard_phy_top -part xc7z020clg484-1
write_schematic -format pdf -force results/schematics/fpga/zedboard_phy_top_synth.pdf
write_schematic -format svg -force results/schematics/fpga/zedboard_phy_top_synth.svg
close_design

exit
