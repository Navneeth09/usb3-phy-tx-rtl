# ============================================================================
# ZedBoard XDC Constraints for USB 3.0 Digital PHY Top Wrapper
# Target Board: Avnet ZedBoard (xc7z020clg484-1)
# ============================================================================

# ----------------------------------------------------------------------------
# 100 MHz Clock Source (On-board Oscillator Pin Y9)
# ----------------------------------------------------------------------------
set_property PACKAGE_PIN Y9 [get_ports clk_100mhz]
set_property IOSTANDARD LVCMOS33 [get_ports clk_100mhz]
create_clock -period 10.000 -name sys_clk_pin -waveform {0.000 5.000} [get_ports clk_100mhz]

# ----------------------------------------------------------------------------
# Reset & Push Buttons
# ----------------------------------------------------------------------------
# Reset Input (BTNC - Center Push Button)
set_property PACKAGE_PIN P16 [get_ports ext_rst_n]
set_property IOSTANDARD LVCMOS25 [get_ports ext_rst_n]

# Manual Send Pulse (BTNU - Up Push Button)
set_property PACKAGE_PIN R18 [get_ports btn_send]
set_property IOSTANDARD LVCMOS25 [get_ports btn_send]

# Control Symbol Flag (BTNL - Left Push Button)
set_property PACKAGE_PIN N15 [get_ports btn_control]
set_property IOSTANDARD LVCMOS25 [get_ports btn_control]

# Auto Stimulus Mode (BTNR - Right Push Button)
set_property PACKAGE_PIN R15 [get_ports sw_auto_mode]
set_property IOSTANDARD LVCMOS25 [get_ports sw_auto_mode]

# ----------------------------------------------------------------------------
# 8-Bit Data Input Switches (SW0 - SW7)
# ----------------------------------------------------------------------------
set_property PACKAGE_PIN F22 [get_ports {sw_data_in[0]}]
set_property IOSTANDARD LVCMOS25 [get_ports {sw_data_in[0]}]

set_property PACKAGE_PIN G22 [get_ports {sw_data_in[1]}]
set_property IOSTANDARD LVCMOS25 [get_ports {sw_data_in[1]}]

set_property PACKAGE_PIN H22 [get_ports {sw_data_in[2]}]
set_property IOSTANDARD LVCMOS25 [get_ports {sw_data_in[2]}]

set_property PACKAGE_PIN F21 [get_ports {sw_data_in[3]}]
set_property IOSTANDARD LVCMOS25 [get_ports {sw_data_in[3]}]

set_property PACKAGE_PIN H19 [get_ports {sw_data_in[4]}]
set_property IOSTANDARD LVCMOS25 [get_ports {sw_data_in[4]}]

set_property PACKAGE_PIN H18 [get_ports {sw_data_in[5]}]
set_property IOSTANDARD LVCMOS25 [get_ports {sw_data_in[5]}]

set_property PACKAGE_PIN M15 [get_ports {sw_data_in[6]}]
set_property IOSTANDARD LVCMOS25 [get_ports {sw_data_in[6]}]

set_property PACKAGE_PIN H17 [get_ports {sw_data_in[7]}]
set_property IOSTANDARD LVCMOS25 [get_ports {sw_data_in[7]}]

# ----------------------------------------------------------------------------
# Board LEDs (LD0 - LD7)
# ----------------------------------------------------------------------------
# LD0..LD4: Recovered Byte Bits [4:0]
set_property PACKAGE_PIN T22 [get_ports {led_recovered_byte[0]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led_recovered_byte[0]}]

set_property PACKAGE_PIN T21 [get_ports {led_recovered_byte[1]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led_recovered_byte[1]}]

set_property PACKAGE_PIN U22 [get_ports {led_recovered_byte[2]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led_recovered_byte[2]}]

set_property PACKAGE_PIN U21 [get_ports {led_recovered_byte[3]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led_recovered_byte[3]}]

set_property PACKAGE_PIN V22 [get_ports {led_recovered_byte[4]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led_recovered_byte[4]}]

# LD5: Decoded Valid Flag
set_property PACKAGE_PIN W22 [get_ports led_valid]
set_property IOSTANDARD LVCMOS33 [get_ports led_valid]

# LD6: Payload & Control Scoreboard Match Flag
set_property PACKAGE_PIN U19 [get_ports led_match]
set_property IOSTANDARD LVCMOS33 [get_ports led_match]

# LD7: Error Flag (Decode or Disparity Error)
set_property PACKAGE_PIN U14 [get_ports led_error]
set_property IOSTANDARD LVCMOS33 [get_ports led_error]
