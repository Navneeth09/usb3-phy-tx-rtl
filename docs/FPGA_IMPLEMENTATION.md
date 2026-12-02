# USB 3.0 Digital PHY FPGA Implementation Guide

**Target FPGA:** Xilinx Zynq-7000 SoC (`xc7z020clg484-1`)  
**Target Board:** Avnet ZedBoard  
**EDA Toolchain:** AMD Vivado v2024.2  
**FPGA Top Module:** `zedboard_phy_top` (`rtl/zedboard_phy_top.v`)  
**Constraint File:** `constraints/zedboard_phy.xdc` (`constraints/zedboard_phy.xdc`)  
**Build Script:** `scripts/build_fpga.tcl`  

---

## 1. Overview

This document describes the FPGA physical implementation architecture, board integration, clocking, constraint specifications, synthesis, place & route, timing closure, power analysis, and bitstream generation for the verified **USB 3.0 Digital Physical Layer (PHY) Transmitter-Receiver Datapath**.

The FPGA design wraps the frozen digital TX (`phy_tx_top`) and RX (`phy_rx_top`) datapath modules into a closed digital loopback system on the Avnet ZedBoard.

---

## 2. FPGA Integration Architecture

```
                                  AVNET ZEDBOARD FPGA (xc7z020clg484-1)
                     ┌─────────────────────────────────────────────────────────────┐
                     │                                                             │
100 MHz Osc (Y9) ───►│ clk_100mhz                                                  │
                     │                                                             │
BTNC Button (P16) ──►│ ext_rst_n ───► Synchronizer ───► sys_rst_n                   │
                     │                                  │                          │
                     │                 ┌────────────────┴──────────────┐           │
                     │                 │                               │           │
SW0-SW7 (F22..H17) ─►│ sw_data_in ────►│   PHY TX DATAPATH             │           │
BTNL Button (N15) ──►│ btn_control ───►│   (phy_tx_top.v)              │           │
BTNU Button (R18) ──►│ btn_send ──────►│   • PRBS-16 Scrambler         │           │
BTNR Button (R15) ──►│ sw_auto_mode ──►│   • 8b/10b Encoder            │           │
                     │                 └───────────────┬───────────────┘           │
                     │                                 │ 10-bit Encoded Symbol     │
                     │                                 │ (Digital Loopback Channel)│
                     │                                 ▼                           │
                     │                 ┌───────────────────────────────┐           │
                     │                 │   PHY RX DATAPATH             │           │
                     │                 │   (phy_rx_top.v)              │           │
                     │                 │   • 8b/10b Decoder            │           │
                     │                 │   • PRBS-16 Descrambler       │           │
                     │                 └───────────────┬───────────────┘           │
                     │                                 │                           │
                     │                                 ▼                           │
                     │                 ┌───────────────────────────────┐           │
                     │                 │   4-Cycle Pipeline Scoreboard │           │
                     │                 └───────────────┬───────────────┘           │
                     │                                 │                           │
LD0-LD4 (T22..V22) ◄─│ led_recovered_byte [4:0] ◄────────┼                           │
LD5 LED (W22)     ◄─│ led_valid ◄──────────────────────┼                           │
LD6 LED (U19)     ◄─│ led_match ◄──────────────────────┼                           │
LD7 LED (U14)     ◄─│ led_error ◄──────────────────────┘                           │
                     └─────────────────────────────────────────────────────────────┘
```

---

## 3. Top-Level Wrapper Specification (`zedboard_phy_top.v`)

The top-level wrapper module provides hardware interfacing and demonstration features:
- **Synchronous Reset Generator:** 2-stage D flip-flop synchronizer converts raw active-low `ext_rst_n` (BTNC) into a metastability-free `sys_rst_n`.
- **Button Pulse One-Shot:** Converts `btn_send` (BTNU) into a single 1-clock-cycle `data_valid` pulse.
- **Auto-Stimulus Generator:** 24-bit 10Hz counter (`24'd9_999_999` @ 100 MHz) provides continuous periodic stimulus (0.1s interval) when `sw_auto_mode` (BTNR) is activated, making recovered bytes visibly flash on ZedBoard LEDs.
- **Pipeline Scoreboard Comparator:** 5-stage pipeline shift register tracks expected bytes over the exact 4-cycle TX$\to$RX latency. Asserts `led_match` (LD6) when recovered byte and control flag match expected inputs bit-for-bit.

---

## 4. Clocking & Constraint Architecture (`zedboard_phy.xdc`)

- **Primary Clock Source:** 100 MHz single-ended LVCMOS33 oscillator on ZedBoard pin `Y9`.
- **Clock Constraint:**
  ```xdc
  create_clock -period 10.000 -name sys_clk_pin -waveform {0.000 5.000} [get_ports clk_100mhz]
  ```
- **I/O Pin Allocations:**
  - `ext_rst_n` (BTNC) $\to$ `P16` (`LVCMOS25`)
  - `btn_send` (BTNU) $\to$ `R18` (`LVCMOS25`)
  - `btn_control` (BTNL) $\to$ `N15` (`LVCMOS25`)
  - `sw_auto_mode` (BTNR) $\to$ `R15` (`LVCMOS25`)
  - `sw_data_in[7:0]` (SW7..SW0) $\to$ `H17`, `M15`, `H18`, `H19`, `F21`, `H22`, `G22`, `F22` (`LVCMOS25`)
  - `led_recovered_byte[4:0]` (LD4..LD0) $\to$ `V22`, `U21`, `U22`, `T21`, `T22` (`LVCMOS33`)
  - `led_valid` (LD5) $\to$ `W22` (`LVCMOS33`)
  - `led_match` (LD6) $\to$ `U19` (`LVCMOS33`)
  - `led_error` (LD7) $\to$ `U14` (`LVCMOS33`)

---

## 5. Synthesis & Implementation Results Summary

| Metric | Out-of-Context TX | Out-of-Context RX | Full Top Synthesized | Full Top Placed & Routed | Available on `xc7z020` | Utilization % |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **Slice LUTs** | 73 | 70 | 202 | 199 | 53,200 | **0.37%** |
| **Slice Registers** | 38 | 42 | 156 | 156 | 106,400 | **0.15%** |
| **Occupied Slices** | — | — | 69 | 69 | 13,300 | **0.52%** |
| **Block RAM** | 0 | 0 | 0 | 0 | 140 | **0.00%** |
| **DSPs** | 0 | 0 | 0 | 0 | 220 | **0.00%** |
| **Bonded IOBs** | 34 | 26 | 21 | 21 | 200 | **10.50%** |
| **Clock Buffers (BUFG)** | 1 | 1 | 1 | 1 | 32 | **3.13%** |

---

## 6. Timing Closure Signoff

- **Target Clock Period:** 10.000 ns (100.00 MHz)
- **Worst Negative Slack (WNS):** **+3.816 ns** (MET)
- **Total Negative Slack (TNS):** **0.000 ns** (MET)
- **Worst Hold Slack (WHS):** **+0.099 ns** (MET)
- **Total Hold Slack (THS):** **0.000 ns** (MET)
- **Maximum Achievable Clock Frequency ($F_{max}$):**
  $$F_{max} = \frac{1}{10.000 \text{ ns} - 3.816 \text{ ns}} = \frac{1}{6.184 \text{ ns}} = \mathbf{161.7 \text{ MHz}}$$

---

## 7. Power Analysis Report

- **Tool Execution:** Vivado `report_power` on fully routed netlist.
- **Total On-Chip Power:** **0.109 W (109 mW)**
- **Dynamic Power:** **0.004 W (4 mW)**
- **Device Static Power:** **0.106 W (106 mW)**

---

## 8. Bitstream Generation Signoff

- **Status:** **Generated Successfully**
- **Bitstream Path:** `results/fpga/zedboard_phy_top.bit`
- **Vivado Version:** AMD Vivado v2024.2 (win64)
- **Target Part:** `xc7z020clg484-1`

---

## 9. Hardware Validation Status

**`NOT PERFORMED`** — Hardware validation on physical ZedBoard silicon was not performed because physical ZedBoard hardware access was unavailable in the current environment.

---

## 10. Simulation Regression Signoff

All 3 functional simulation testbenches were re-executed following FPGA implementation:
- `tb/tb_phy_tx.v`: **100% PASS** (1347 transactions, 0 errors)
- `tb/tb_phy_rx.v`: **100% PASS** (Unit tests & descrambler reversibility clean)
- `tb/tb_phy_loopback.v`: **100% PASS** (1331 transactions, 1328 scoreboard matches, 0 mismatches, exact 4-cycle latency)
