# USB 3.0 PHY Transmitter — RTL Design & Verification

Synthesizable Verilog implementation and self-checking verification environment for the digital transmitter (TX) datapath of a USB 3.0-style Physical Layer (PHY).

---

## Overview

This project implements the digital TX datapath of a USB 3.0-style PHY in synthesizable SystemVerilog/Verilog (IEEE 1364-2001). The pipeline processes 8-bit input bytes through a 16-bit linear feedback shift register (LFSR) scrambler and an 8b/10b encoder to produce a 10-bit line-coded parallel symbol with running disparity tracking.

```
Input Byte (8-bit)
       ↓
PRBS-16 Scrambler
       ↓
8b/10b Encoder
       ↓
Encoded Symbol (10-bit)
```

> [!NOTE]  
> This project focuses exclusively on the **digital PHY transmitter datapath**. It does **not** include physical-layer analog components (PMA), high-speed serializer/deserializer (GT transceivers), 5-Gbps serial differential I/O, Clock and Data Recovery (CDR), Link Training and Status State Machine (LTSSM), or higher-level USB protocol stack layers.

---

## Features

- **PRBS-16 LFSR Scrambler:** Synthesizable 16-bit linear feedback shift register implementation using the USB 3.0 standard polynomial.
- **8b/10b Encoder:** Complete 5b/6b and 3b/4b sub-block encoder mapping 8-bit bytes to 10-bit DC-balanced symbols.
- **Running Disparity Tracking:** Dynamic $RD-$ / $RD+$ state tracking with automatic disparity inversion and correction.
- **256 Data Symbol Support:** Full coverage of all 256 data bytes ($D0.0$ through $D31.7$).
- **12 K-Code Control Symbol Support:** Complete support for all 12 standard 8b/10b control codes ($K28.0$ through $K30.7$).
- **K28.5 COM Handling:** Dedicated COMMA detection and scrambler bypass logic.
- **Synchronous 2-Stage Pipeline:** Deterministic input-to-encoded-symbol latency contract of **EXACTLY 2 Clock Cycles**.
- **Asynchronous Active-Low Reset:** Synchronized reset assertion and clean pipeline clearing.
- **Self-Checking Verification Suite:** Complete testbench featuring independent behavioral reference models and zero-tolerance scoreboarding.

---

## Architecture

The transmitter consists of two cascaded, synchronous pipeline stages:

```
data_in[7:0]
data_valid
is_control
com
        │
        ▼
+-------------------+
|   PRBS-16         |   Stage 1: LFSR Scrambler
|   Scrambler       |   scrambler_byte.v
+-------------------+
        │
        ▼  (Cycle N+1)
+-------------------+
|   8b/10b Encoder  |   Stage 2: Line Coding & Disparity
| + Running         |   encoder_8b10b.v
|   Disparity       |
+-------------------+
        │
        ▼  (Cycle N+2)
encoded_symbol[9:0]
encoded_valid
rd_out
```

### Pipeline Latency & Timing
- **Cycle $N$:** Input transaction (`data_in`, `is_control`, `com`, `data_valid`) accepted.
- **Cycle $N+1$:** Stage 1 outputs 8-bit scrambled byte (`scrambled_byte`, `scrambled_valid`).
- **Cycle $N+2$:** Stage 2 outputs 10-bit line-coded symbol (`encoded_symbol`, `encoded_valid`, `rd_out`).
- **Total Pipeline Latency:** **EXACTLY 2 CLOCK CYCLES**.

---

## Top-Level Interface

```verilog
module phy_tx_top (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [7:0]  data_in,
    input  wire        data_valid,
    input  wire        is_control,
    input  wire        com,

    output wire [7:0]  scrambled_byte,
    output wire        scrambled_valid,
    output wire [9:0]  encoded_symbol,
    output wire        encoded_valid,
    output wire        rd_out
);
```

### Signal Definitions
| Signal | Direction | Width | Description |
| :--- | :--- | :--- | :--- |
| `clk` | Input | 1 | Master clock domain (100 MHz target frequency) |
| `rst_n` | Input | 1 | Active-low asynchronous reset |
| `data_in` | Input | 8 | 8-bit parallel input byte or K-code character |
| `data_valid` | Input | 1 | Active-high valid flag for `data_in` |
| `is_control` | Input | 1 | Symbol classification ($0 = \text{Data byte } Dxx.y$, $1 = \text{Control code } Kxx.y$) |
| `com` | Input | 1 | Scrambler enable gate ($1 = \text{Active scrambling}$, $0 = \text{Freeze LFSR}$) |
| `scrambled_byte` | Output | 8 | Stage 1 output: 8-bit scrambled data byte (Cycle $N+1$) |
| `scrambled_valid` | Output | 1 | Stage 1 output valid flag (Cycle $N+1$) |
| `encoded_symbol` | Output | 10 | Stage 2 output: 10-bit 8b/10b line-coded symbol (Cycle $N+2$) |
| `encoded_valid` | Output | 1 | Stage 2 output valid flag (Cycle $N+2$) |
| `rd_out` | Output | 1 | Stage 2 output: Running disparity state after symbol ($0 = RD-$, $1 = RD+$, Cycle $N+2$) |

---

## Scrambler (`scrambler_byte.v`)

The scrambling module implements a 16-bit PRBS LFSR conforming to the USB 3.0 specification:
- **Galois Polynomial:** $G(X) = X^{16} + X^5 + X^4 + X^3 + 1$
- **Initial LFSR Seed:** `16'hFFFF`
- **Feedback Tap Logic:** `lfsr[15] ^ lfsr[4] ^ lfsr[3] ^ lfsr[2]`
- **Processing Order:** LSB-first (8 LFSR shifts per valid data byte)
- **Control Code Bypass:** When `is_control = 1` or `com = 0`, input bytes pass unscrambled and LFSR stepping is held.
- **COMMA Handling:** Assertion of `com` gates LFSR advance during framing sequences.

---

## 8b/10b Encoder (`encoder_8b10b.v`)

The line encoder maps 8-bit bytes to 10-bit DC-balanced symbols using standard 5b/6b and 3b/4b sub-block partitioning:
- **Partitioning:** Input byte $[HGFEDCBA]$ is split into 5b sub-block $[EDCBA]$ ($e5$) and 3b sub-block $[HGF]$ ($e3$).
- **Disparity Tracking:** Calculates intermediate disparity (`rd_mid`) between 6b and 4b blocks, updating final running disparity (`rd_out`) on every valid clock cycle.
- **Data Symbol Support:** Covers all 256 standard data bytes ($D0.0$ to $D31.7$).
- **Supported Control Symbols (12 K-Codes):**
  - $K28.0$ (`0x1C` - SKP)
  - $K28.1$ (`0x3C`)
  - $K28.2$ (`0x5C`)
  - $K28.3$ (`0x7C`)
  - $K28.4$ (`0x9C`)
  - $K28.5$ (`0xBC` - COMMA)
  - $K28.6$ (`0xDC`)
  - $K28.7$ (`0xFC`)
  - $K23.7$ (`0xF7`)
  - $K27.7$ (`0xFB`)
  - $K29.7$ (`0xFD`)
  - $K30.7$ (`0xFE`)

---

## Verification Results

The design was verified using AMD Vivado 2024.2 `xsim` via the self-checking testbench (`tb/tb_phy_tx.v`). The verification suite includes automated reference models for scrambling, encoding, and running disparity.

### Measured Coverage & Summary Metrics
- **Total Transactions Driven:** 1,347
- **Data Byte Coverage:** **256 / 256 (100.0%)**
- **Supported K-Code Coverage:** **12 / 12 (100.0%)**
- **Running Disparity Transitions ($RD- \to RD+$):** 454
- **Running Disparity Transitions ($RD+ \to RD-$):** 454
- **Data $\to$ Data Transitions:** 1,125
- **Data $\to$ Control Transitions:** 94
- **Control $\to$ Data Transitions:** 94
- **Control $\to$ Control Transitions:** 34
- **Idle Cycles Exercised:** 399
- **Reset Scenarios:** 2
- **Scoreboard Mismatches:** **0**

```
=========================================================================
FINAL TX VERIFICATION RESULT: PASS
=========================================================================
```

---

## Synthesis Results

Synthesized using AMD Vivado 2024.2 targeting the Xilinx Zynq-7000 SoC (`xc7z020clg484-1` / Avnet ZedBoard):

| Resource | Utilization | Available | Utilization % |
| :--- | :--- | :--- | :--- |
| **Slice LUTs** | **73** | 53,200 | **0.14%** |
| **Slice Registers** | **38** | 106,400 | **0.04%** |
| **Design Rule Violations** | **0 Errors, 0 Critical Warnings, 0 Latches** | — | **PASS** |

---

## Project Directory Structure

```
usb3-tx-phy/
│
├── rtl/
│   ├── phy_tx_top.v        # Top-level TX PHY module
│   ├── scrambler_byte.v    # PRBS-16 LFSR byte scrambler
│   └── encoder_8b10b.v     # 8b/10b encoder & running disparity tracker
│
├── tb/
│   └── tb_phy_tx.v         # Self-checking verification testbench
│
├── docs/
│   ├── TX_INTERFACE_SPEC.md # Hardware interface specification
│   ├── schematic/          # Generated module schematics
│   └── analysis/           # Synthesis area & power reports
│
├── results/
│   ├── simulation/
│   │   └── TX_VERIFICATION_REPORT.md # Comprehensive verification report
│   └── synthesis/
│       └── TX_SYNTHESIS_REPORT.md    # Synthesis resource utilization report
│
├── README.md               # Project documentation
└── .gitignore              # EDA tool & workspace ignore file
```

---

## Project Status

```
TX DIGITAL DATAPATH: COMPLETE
TX VERIFICATION: PASSED
TX SYNTHESIS: PASSED
```
