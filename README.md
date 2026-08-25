# USB 3.0 PHY TX/RX RTL Datapath

Synthesizable Verilog (IEEE 1364-2001) implementation of a USB 3.0-style digital Physical Layer (PHY) datapath. The transmitter (TX) datapath is fully implemented, verified, and synthesized. The complementary receiver (RX) datapath is currently under active development to achieve a complete end-to-end digital communication path.

> [!NOTE]  
> This project focuses exclusively on the **digital PHY datapath**. It does **not** implement physical-layer analog components (PMA), SerDes / GT transceivers, Clock and Data Recovery (CDR), physical differential I/O, Link Training and Status State Machine (LTSSM), or the higher-level USB protocol stack.

---

## Current Status

### TX Datapath — COMPLETE ✓

```
8-bit Input
    ↓
PRBS-16 Scrambler
    ↓
8b/10b Encoder
    ↓
10-bit Encoded Symbol
```

- **Synthesizable RTL:** Pure Verilog-2001 synchronous 2-stage pipeline.
- **PRBS-16 Scrambler:** Polynomial $G(X) = X^{16} + X^5 + X^4 + X^3 + 1$ with initial seed `16'hFFFF`.
- **8b/10b Encoder:** Complete 5b/6b + 3b/4b sub-block encoder with dynamic running disparity ($RD-$ / $RD+$) tracking.
- **Full Coverage:** 256/256 data bytes ($D0.0$ to $D31.7$) and 12/12 supported K-codes ($K28.0$ to $K30.7$).
- **Deterministic Latency:** Fixed **2 clock cycles** from input byte to encoded 10-bit symbol.
- **Synthesis:** Passed cleanly under AMD Vivado 2024.2 targeting Xilinx Zynq-7000 (`xc7z020clg484-1`).

### RX Datapath — UNDER CONSTRUCTION 🚧

```
10-bit Encoded Symbol
    ↓
8b/10b Decoder
    ↓
PRBS-16 Descrambler
    ↓
8-bit Recovered Data
```

The complementary receiver datapath is being developed to decode 10-bit line symbols, track running disparity, and descramble data back to 8-bit output bytes. RX RTL implementation and complete end-to-end verification are currently in progress.

---

## Complete Digital Communication Path

```
                      TX DATAPATH
                     8-bit Data
                         ↓
                 PRBS-16 Scrambler
                         ↓
                   8b/10b Encoder
                         ↓
              10-bit Parallel Channel
                         ↓
                   8b/10b Decoder
                         ↓
                PRBS-16 Descrambler
                         ↓
                     8-bit Data
                      RX DATAPATH
```

The ultimate objective of this project is deterministic end-to-end digital data recovery across the integrated TX and RX datapaths.

---

## TX Verification & Synthesis Results

The TX datapath was verified using a self-checking testbench (`tb/tb_phy_tx.v`) featuring automated reference models for scrambling, encoding, and running disparity tracking.

| Metric | Result |
| :--- | :--- |
| **Data Byte Coverage** | 256 / 256 (100%) |
| **Supported K-Code Coverage** | 12 / 12 (100%) |
| **Total Transactions Driven** | 1,347 |
| **Scoreboard Mismatches** | **0** |
| **TX Pipeline Latency** | **2 clock cycles** |
| **Vivado 2024.2 Synthesis** | **PASS** |

### Resource Utilization (`xc7z020clg484-1`)
- **Slice LUTs:** 73 (0.14%)
- **Slice Registers:** 38 (0.04%)
- **Critical Warnings:** 0
- **Latches:** 0

---

## Repository Structure

```
usb3-tx-phy-rtl/
├── rtl/
│   ├── phy_tx_top.v            # Top-level TX PHY module
│   ├── scrambler_byte.v        # PRBS-16 LFSR byte scrambler
│   └── encoder_8b10b.v         # 8b/10b encoder & disparity tracker
├── tb/
│   └── tb_phy_tx.v             # Self-checking TX verification testbench
├── docs/
│   ├── TX_INTERFACE_SPEC.md     # Hardware interface specification
│   ├── schematic/              # Module schematic diagrams
│   └── analysis/               # Area & power analysis reports
├
|── README.md                   # Project documentation
└── .gitignore                  # EDA tool ignore rules
```

---

## Development Roadmap

- [x] TX architecture design
- [x] PRBS-16 LFSR scrambler RTL
- [x] 8b/10b encoder & disparity tracker RTL
- [x] TX self-checking testbench & 100% verification
- [x] TX Vivado synthesis & timing validation
- [ ] RX architecture design
- [ ] 8b/10b decoder RTL
- [ ] PRBS-16 descrambler RTL
- [ ] TX $\to$ RX digital loopback verification
- [ ] Complete digital communication datapath verification

---

## Project Status

```
TX DATAPATH: VERIFIED ✓
RX DATAPATH: UNDER PROGRESS
COMPLETE TX→RX DIGITAL COMMUNICATION DATAPATH: IN DEVELOPMENT
```

---

## Author

- **Navneeth** ([@Navneeth09](https://github.com/Navneeth09))
- **Uttam Reddy** ([@Uttam029](https://github.com/Uttam029))

