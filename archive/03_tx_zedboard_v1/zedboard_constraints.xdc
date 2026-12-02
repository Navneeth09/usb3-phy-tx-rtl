## ============================================================================
## ZedBoard Constraints - VERIFIED CORRECT FOR CLG484 PACKAGE
## Using only valid ZedBoard pins
## ============================================================================

## System Clock - 100MHz
set_property -dict {PACKAGE_PIN Y9 IOSTANDARD LVCMOS33} [get_ports clk]
create_clock -period 10.000 -name sys_clk_pin -waveform {0.000 5.000} -add [get_ports clk]

## ============================================================================
## Buttons
## ============================================================================
## Reset - Center Button (BTNC)
set_property -dict {PACKAGE_PIN P16 IOSTANDARD LVCMOS18} [get_ports reset]

## K-Code - Up Button (BTNU)  
set_property -dict {PACKAGE_PIN T18 IOSTANDARD LVCMOS18} [get_ports is_k_code]

## ============================================================================
## Switches SW0-SW7 (8 switches available on ZedBoard)
## ============================================================================
set_property -dict {PACKAGE_PIN F22 IOSTANDARD LVCMOS18} [get_ports enable]
set_property -dict {PACKAGE_PIN G22 IOSTANDARD LVCMOS18} [get_ports {data_in[0]}]
set_property -dict {PACKAGE_PIN H22 IOSTANDARD LVCMOS18} [get_ports {data_in[1]}]
set_property -dict {PACKAGE_PIN F21 IOSTANDARD LVCMOS18} [get_ports {data_in[2]}]
set_property -dict {PACKAGE_PIN H19 IOSTANDARD LVCMOS18} [get_ports {data_in[3]}]
set_property -dict {PACKAGE_PIN H18 IOSTANDARD LVCMOS18} [get_ports {data_in[4]}]
set_property -dict {PACKAGE_PIN H17 IOSTANDARD LVCMOS18} [get_ports {data_in[5]}]
set_property -dict {PACKAGE_PIN M15 IOSTANDARD LVCMOS18} [get_ports {data_in[6]}]
set_property -dict {PACKAGE_PIN L16 IOSTANDARD LVCMOS18} [get_ports {data_in[7]}]

## ============================================================================
## LEDs LD0-LD7 (8 LEDs available)
## ============================================================================
set_property -dict {PACKAGE_PIN T22 IOSTANDARD LVCMOS33} [get_ports {encoded_out[0]}]
set_property -dict {PACKAGE_PIN T21 IOSTANDARD LVCMOS33} [get_ports {encoded_out[1]}]
set_property -dict {PACKAGE_PIN U22 IOSTANDARD LVCMOS33} [get_ports {encoded_out[2]}]
set_property -dict {PACKAGE_PIN U21 IOSTANDARD LVCMOS33} [get_ports {encoded_out[3]}]
set_property -dict {PACKAGE_PIN V22 IOSTANDARD LVCMOS33} [get_ports {encoded_out[4]}]
set_property -dict {PACKAGE_PIN W22 IOSTANDARD LVCMOS33} [get_ports {encoded_out[5]}]
set_property -dict {PACKAGE_PIN U19 IOSTANDARD LVCMOS33} [get_ports {encoded_out[6]}]
set_property -dict {PACKAGE_PIN U14 IOSTANDARD LVCMOS33} [get_ports {encoded_out[7]}]

## Valid Output - Use RGB LED or separate indicator
set_property -dict {PACKAGE_PIN V13 IOSTANDARD LVCMOS33} [get_ports valid_out]

## ============================================================================
## Configuration
## ============================================================================
set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]