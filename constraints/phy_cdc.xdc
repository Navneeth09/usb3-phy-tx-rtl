# ============================================================================
# Dual-Clock CDC Constraints for USB 3.0 Digital PHY RX (phy_rx_cdc_top)
# Target Device: Xilinx Zynq-7000 (xc7z020clg484-1)
# ============================================================================

# Independent Asynchronous Clocks: rx_clk (100 MHz nominal) & sys_clk (100 MHz nominal)
create_clock -period 10.000 -name rx_clk  -waveform {0.000 5.000} [get_ports rx_clk]
create_clock -period 10.000 -name sys_clk -waveform {0.000 5.000} [get_ports sys_clk]

# Bound Gray-code CDC pointer skew to < 1 clock cycle using -datapath_only
set_max_delay -datapath_only \
    -from [get_cells -hier -filter {NAME =~ *u_elastic_fifo/wr_ptr_gray_reg*}] \
    -to   [get_cells -hier -filter {NAME =~ *u_elastic_fifo/wr_ptr_gray_r1_reg*}] \
    8.000

set_max_delay -datapath_only \
    -from [get_cells -hier -filter {NAME =~ *u_elastic_fifo/rd_ptr_gray_reg*}] \
    -to   [get_cells -hier -filter {NAME =~ *u_elastic_fifo/rd_ptr_gray_w1_reg*}] \
    8.000

# Elastic FIFO RAM read-data crossing (pointer-synchronized, bounded datapath)
set_max_delay -datapath_only \
    -from [get_clocks rx_clk] \
    -to   [get_cells -hier -filter {NAME =~ *u_elastic_fifo/rd_data_reg*}] \
    8.000

# Asynchronous reset synchronizer / recovery paths
set_false_path -from [get_ports rx_rst_n]
set_false_path -from [get_ports sys_rst_n]
