# USB 3.0 Digital PHY TX/RX RTL Datapath & FPGA Implementation

Synthesizable Verilog-2001 implementation and FPGA realization of a complete **USB 3.0 Physical Layer (PHY) Digital Datapath**. The repository includes fully verified transmitter (TX) and receiver (RX) datapaths, integrated in a closed digital loopback configuration, and targeted to the **Avnet ZedBoard** (Xilinx Zynq-7000 SoC `xc7z020clg484-1`) with 100% timing closure, power estimation, and bitstream generation.

> [!NOTE]  
> This project focuses exclusively on the **digital PHY datapath**. It does **not** implement physical-layer analog components (PMA), SerDes / GT transceivers, Clock and Data Recovery (CDR), physical differential I/O, Link Training and Status State Machine (LTSSM), or the higher-level USB protocol stack.

---

## 1. System Architecture

```
                                     USB 3.0 DIGITAL PHY DATAPATH
                                    ==============================

          +----------------------------------------------------------------------------------+
          |                                  TX DATAPATH                                     |
          |  8-bit Input Data  ──►  PRBS-16 Scrambler  ──►  8b/10b Encoder  ──►  10-bit Symbol|
          +--------------------------------─────────┬----------------------------------------+
                                                    │
                                                    │ 10-bit Parallel Digital Channel
                                                    │ (Deterministic 2-Cycle TX Latency)
                                                    ▼
          +----------------------------------------------------------------------------------+
          |                                  RX DATAPATH                                     |
          |  10-bit Symbol     ──►  8b/10b Decoder    ──►  PRBS-16 Descrambler ──► 8-bit Output |
          +----------------------------------------------------------------------------------+
                                                    │
                                                    │ Deterministic 2-Cycle RX Latency
                                                    ▼
                                     Recovered 8-bit Data Payload
                               (Exact 4-Cycle End-to-End Pipeline Latency)
```

---

## 2. Key Technical Specifications

- **Verilog Standard:** IEEE 1364-2001 Synthesizable RTL.
- **PRBS-16 Scrambler / Descrambler:**
  - Generator Polynomial: $G(X) = X^{16} + X^5 + X^4 + X^3 + 1$.
  - Initial Seed: `16'hFFFF`.
  - LFSR advance: 8 shifts per byte (LSB-first) on valid data payload; frozen on control symbols (`is_control=1`) or COM bypass (`com=0`).
- **8b/10b Line Code & Disparity Tracker:**
  - Standard 5b/6b + 3b/4b lookup table partition with running disparity ($RD-$ / $RD+$) tracking.
  - Complete support for all **12 standard 8b/10b Control Symbols (K-codes)**: $K28.0 \dots K28.7$, $K23.7, K27.7, K29.7, K30.7$.
  - Full data payload coverage across all 256 byte values ($D0.0 \dots D31.7$).
- **RX Line Decoder & Error Checking:**
  - Unambiguous 10b to 8b payload recovery and K-code vs. D-code classification.
  - Real-time invalid code-group detection (`decode_error`) and running disparity check (`disparity_error`).
- **Pipeline Latency Contract:**
  - TX Datapath Latency: **EXACTLY 2 Clock Cycles** ($N \to N+2$).
  - RX Datapath Latency: **EXACTLY 2 Clock Cycles** ($N+2 \to N+4$).
  - End-to-End Loopback Latency: **EXACTLY 4 Clock Cycles** ($N \to N+4$).

---

## 3. Verification & FPGA Implementation Matrix

| Milestone / Task | Status | Tool / Target Device | Key Results & Metrics |
| :--- | :--- | :--- | :--- |
| **TX Simulation Verification** | **PASS** | AMD Vivado `xsim` | 1347 transactions, 256/256 data, 12/12 K-codes, invalid-K detection, 0 errors, 2-cycle latency. |
| **RX Simulation Verification** | **PASS** | AMD Vivado `xsim` | 8b/10b unit test PASS, PRBS-16 descrambler reversibility PASS, 2-cycle latency. |
| **TX$\to$RX Loopback Regression** | **PASS** | AMD Vivado `xsim` | 1331 transactions, 1328 scoreboard matches, 0 mismatches, 4-cycle latency. |
| **ZedBoard Top Wrapper Sim** | **PASS** | AMD Vivado `xsim` | Manual + 36 auto-mode pulses (incl. `4'hF` K28.5 slots & `0x0F` invalid-K error flag), 0 errors. |
| **K28.5 Comma Aligner Sim** | **PASS** | AMD Vivado `xsim` | All 10 bit-slip offsets (`0..9`), both K28.5 polarities (`RD-`/`RD+`), full TX$\to$RX recovery, 0 errors. |
| **Dual-Clock CDC & SKP Sim** | **PASS** | AMD Vivado `xsim` | Async Gray-FIFO (`rx_clk` $\leftrightarrow$ `sys_clk`), $\pm$20,000 ppm & +300 ppm drift, pairwise SKP drop & elastic hold, 0 errors. |
| **FPGA Top Synthesis & P&R** | **PASS** | `xc7z020clg484-1` | `zedboard_phy_top`: 220 Slice LUTs (0.41%), 183 FFs (0.17%), 0 latches. |
| **Timing Closure (FPGA Top)** | **PASS** | AMD Vivado 2024.2 | 100 MHz constraint ($10.0 \text{ ns}$). **WNS = +3.027 ns**, **WHS = +0.119 ns** ($F_{max} = 143.4 \text{ MHz}$). |
| **Dual-Clock CDC P&R & STA** | **PASS** | `xc7z020clg484-1` | `phy_rx_cdc_top`: 211 LUTs (8 LUTRAM), 132 FFs; `rx_clk` WNS **+2.977 ns**, `sys_clk` WNS **+3.448 ns**, `max_delay` MET. |
| **Power Estimation** | **PERFORMED** | Vivado `report_power` | Total On-Chip Power (`zedboard_phy_top`): **0.109 W (109 mW)** (Dynamic: 3 mW, Static: 106 mW). |
| **DRC & Bitstream Generation** | **SUCCESS** | Vivado Bitgen | 0 DRC errors (`zedboard_phy_top.bit` generated at `results/fpga/zedboard_phy_top.bit`). |
| **Hardware Validation** | **NOT PERFORMED** | Physical ZedBoard | Physical ZedBoard hardware access was unavailable in current environment. |

---

## 4. Repository Structure

```
usb3-digital-phy/
├── README.md                   # Main project documentation
├── LICENSE                     # MIT License
├── .gitignore                  # Git ignore rules for EDA tools
│
├── rtl/                        # Synthesizable Verilog-2001 Source Files
│   ├── phy_tx_top.v            # Top-level TX PHY datapath module
│   ├── scrambler_byte.v        # PRBS-16 LFSR byte scrambler
│   ├── encoder_8b10b.v         # 8b/10b encoder, disparity tracker & invalid-K check
│   ├── phy_rx_top.v            # Single-clock RX PHY datapath (optional comma aligner)
│   ├── phy_rx_cdc_top.v        # Dual-clock RX PHY with comma aligner & CDC elastic FIFO
│   ├── comma_aligner.v         # K28.5 comma detector & 10-bit barrel-shifter aligner
│   ├── async_elastic_fifo.v    # Gray-coded dual-clock CDC FIFO with SKP compensation
│   ├── decoder_10b8b.v         # 8b/10b decoder & error checker
│   ├── descrambler_byte.v      # PRBS-16 LFSR byte descrambler
│   └── zedboard_phy_top.v      # FPGA top-level wrapper with demonstration logic
│
├── tb/                         # Self-Checking Verification Testbenches
│   ├── tb_phy_tx.v             # Comprehensive TX verification suite (incl. invalid-K)
│   ├── tb_phy_rx.v             # RX functional & unit test suite
│   ├── tb_phy_loopback.v       # Integrated end-to-end TX->RX loopback regression
│   ├── tb_zedboard_phy.v       # ZedBoard wrapper manual & auto-mode testbench
│   ├── tb_comma_aligner.v      # Bit-slip 0..9 comma alignment & TX->RX recovery suite
│   └── tb_cdc_elastic.v        # Dual-clock CDC & SKP clock-drift compensation suite
│
├── docs/                       # Architecture & Interface Documentation
│   ├── TX_INTERFACE_SPEC.md     # TX datapath specification & pipeline contracts
│   ├── RX_INTERFACE_SPEC.md     # RX datapath specification & pipeline contracts
│   ├── RX_ARCHITECTURE.md       # RX microarchitecture design document
│   └── FPGA_IMPLEMENTATION.md   # FPGA implementation architecture document
│
├── constraints/                # Xilinx XDC Board Constraints
│   ├── zedboard_phy.xdc        # Avnet ZedBoard pin & clock constraints
│   └── phy_cdc.xdc             # Dual-clock CDC & -datapath_only max-delay constraints
│
├── scripts/                    # Automation Scripts
│   ├── build_fpga.tcl          # Reproducible Vivado build script (Synth -> Bitstream)
│   └── build_cdc_check.tcl     # Dual-clock CDC synthesis, P&R & report_cdc signoff
│
└── results/                    # Verification Logs, Schematics & Figures
    ├── simulation/             # Verified xsim loopback regression output
    │   └── xsim_loopback_summary.txt
    ├── schematics/             # Vivado RTL schematics (PDF & SVG)
    │   ├── SCHEMATICS_INDEX.txt
    │   ├── tx/
    │   ├── rx/
    │   ├── system/
    │   └── fpga/
    └── figures/                # Analysis plots, schematics & waveforms
        ├── plots/
        ├── schematics/
        └── waveforms/

archive/                        # Chronological Earlier Coursework Prototypes
├── 01_scrambler_prototype/     # Initial PRBS-16 LFSR prototypes & schematic
├── 02_tx_coursework_dsd/       # Early TX-only 8b/10b + scrambler modules
└── 03_tx_zedboard_v1/          # Initial ZedBoard TX-only wrapper & XDC

> *Note: Generated FPGA implementation outputs (`results/fpga/*.txt`, `*.bit`) are produced locally by running `scripts/build_fpga.tcl` and excluded from Git tracking via `.gitignore`.*
```

---

## 5. How to Run Verification Simulations

The testbenches can be executed using AMD Vivado Simulator (`xvlog`, `xelab`, `xsim`) from the command line:

### Run End-to-End TX $\to$ RX Loopback Regression:
```powershell
xvlog tb/tb_phy_loopback.v rtl/decoder_10b8b.v rtl/descrambler_byte.v rtl/phy_rx_top.v rtl/scrambler_byte.v rtl/encoder_8b10b.v rtl/phy_tx_top.v
xelab tb_phy_loopback -s tb_phy_loopback_sim
xsim tb_phy_loopback_sim -R
```

### Run TX Verification Suite:
```powershell
xvlog tb/tb_phy_tx.v rtl/scrambler_byte.v rtl/encoder_8b10b.v rtl/phy_tx_top.v
xelab tb_phy_tx -s tb_phy_tx_sim
xsim tb_phy_tx_sim -R
```

### Run RX Verification Suite:
```powershell
xvlog tb/tb_phy_rx.v rtl/decoder_10b8b.v rtl/descrambler_byte.v rtl/phy_rx_top.v rtl/scrambler_byte.v rtl/encoder_8b10b.v rtl/phy_tx_top.v
xelab tb_phy_rx -s tb_phy_rx_sim
xsim tb_phy_rx_sim -R
```

### Run ZedBoard Wrapper Verification:
```powershell
xvlog tb/tb_zedboard_phy.v rtl/zedboard_phy_top.v rtl/scrambler_byte.v rtl/encoder_8b10b.v rtl/phy_tx_top.v rtl/decoder_10b8b.v rtl/descrambler_byte.v rtl/phy_rx_top.v
xelab tb_zedboard_phy -s tb_zedboard_phy_sim
xsim tb_zedboard_phy_sim -R
```

### Run K28.5 Comma Aligner Verification (0..9 Bit-Slip Offsets):
```powershell
xvlog tb/tb_comma_aligner.v rtl/comma_aligner.v rtl/decoder_10b8b.v rtl/descrambler_byte.v rtl/phy_rx_top.v rtl/scrambler_byte.v rtl/encoder_8b10b.v rtl/phy_tx_top.v
xelab tb_comma_aligner -s tb_comma_aligner_sim
xsim tb_comma_aligner_sim -R
```

### Run Dual-Clock CDC & SKP Elastic Buffer Verification:
```powershell
xvlog tb/tb_cdc_elastic.v rtl/async_elastic_fifo.v rtl/phy_rx_cdc_top.v rtl/comma_aligner.v rtl/decoder_10b8b.v rtl/descrambler_byte.v rtl/scrambler_byte.v rtl/encoder_8b10b.v rtl/phy_tx_top.v
xelab tb_cdc_elastic -s tb_cdc_elastic_sim
xsim tb_cdc_elastic_sim -R
```

---

## 6. How to Reproduce FPGA Implementation

To run the complete FPGA build flow (synthesis, opt, place, route, timing/power reports, and bitstream generation) targeting the Avnet ZedBoard (`xc7z020clg484-1`):

```powershell
vivado -mode batch -source scripts/build_fpga.tcl
```

All implementation logs, timing summaries, power reports, and the output bitstream will be written to `results/fpga/`.

---

## 7. License

This project is open-source under the [MIT License](LICENSE).

---

## Author

- **Navneeth** ([@Navneeth09](https://github.com/Navneeth09)) — RTL Design & Verification Engineer
