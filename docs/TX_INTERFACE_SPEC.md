# USB 3.0 PHY TX Datapath Interface Specification

**Baseline Version:** `PHASE_3_TX_FROZEN`  
**Target Device:** Xilinx Zynq-7000 SoC (`xc7z020clg484-1` / Avnet ZedBoard)  
**EDA Toolchain:** Xilinx Vivado v2024.2  
**Top Module:** `phy_tx_top`  

---

## 1. Purpose
This specification documents the baseline interface, pipeline timing contracts, LFSR scrambling rules, 8b/10b line-coding rules, running disparity tracking, and reset contracts for the verified **USB 3.0 Physical Layer (PHY) Transmitter Datapath**. This interface is frozen at Phase 3 as the baseline for downstream RX development and system integration.

---

## 2. Block Diagram

```
                       USB 3.0 PHY TX DATAPATH PIPELINE
                      ==================================

 Top Input Ports:                                                     Top Output Ports:
  • clk                                                                • scrambled_byte [7:0]
  • rst_n                                                              • scrambled_valid
  • data_in [7:0]                                                      • encoded_symbol [9:0]
  • data_valid                                                         • encoded_valid
  • is_control                                                         • rd_out
  • com

          ┌─────────────────────────────────────────────────────────┐
          │ Cycle N (Inputs Accepted)                               │
          │  data_in[N], data_valid[N], is_control[N], com[N]       │
          └────────────────────────────┬────────────────────────────┘
                                       │
                                       ▼
       ┌───────────────────────────────────────────────────────────────┐
       │ STAGE 1: LFSR Scrambler (scrambler_byte.v)                    │
       │  • Polynomial: G(X) = X^16 + X^5 + X^4 + X^3 + 1               │
       │  • PRBS-16 Seed: 16'hFFFF                                     │
       │  • Scrambling: data_in[i] ^ LFSR[15] (LSB-first)               │
       │  • Control Bypass: Passes unscrambled when is_control=1/com=0  │
       └───────────────────────────────┬───────────────────────────────┘
                                       │
                                       ▼ (Cycle N+1 Registers)
          ┌─────────────────────────────────────────────────────────┐
          │ Stage 1 Outputs (Cycle N+1)                             │
          │  scrambled_byte[N], scrambled_valid[N], is_control[N]   │
          └────────────────────────────┬────────────────────────────┘
                                       │
                                       ▼
       ┌───────────────────────────────────────────────────────────────┐
       │ STAGE 2: 8b/10b Encoder (encoder_8b10b.v)                     │
       │  • Sub-block Slicing: e5 = din[4:0], e3 = din[7:5]             │
       │  • Intermediate Disparity: rd_mid passed 5b/6b -> 3b/4b       │
       │  • Control Symbols: K28.0..K28.7, K23.7, K27.7, K29.7, K30.7   │
       │  • Running Disparity: rd_out updated on posedge clk           │
       └───────────────────────────────┬───────────────────────────────┘
                                       │
                                       ▼ (Cycle N+2 Registers)
          ┌─────────────────────────────────────────────────────────┐
          │ Stage 2 Outputs (Cycle N+2)                             │
          │  encoded_symbol[N], encoded_valid[N], rd_out[N]         │
          └─────────────────────────────────────────────────────────┘
```

---

## 3. Port Table

| Port Name | Direction | Width | Type | Description |
|-----------|-----------|-------|------|-------------|
| `clk` | Input | 1 | Clock | Global 100 MHz clock domain |
| `rst_n` | Input | 1 | Reset | Active-low asynchronous reset |
| `data_in` | Input | 8 | Data | 8-bit input data byte or K-code character |
| `data_valid` | Input | 1 | Control | High when `data_in` contains valid data |
| `is_control` | Input | 1 | Control | 0 = Data symbol (D-code), 1 = Control symbol (K-code) |
| `com` | Input | 1 | Control | Scrambler enable gate (1 = active scrambling, 0 = freeze LFSR) |
| `scrambled_byte` | Output | 8 | Data | 8-bit scrambled byte (Stage 1 output, Cycle N+1) |
| `scrambled_valid` | Output | 1 | Control | Stage 1 output valid flag (Cycle N+1) |
| `encoded_symbol` | Output | 10 | Data | 10-bit line-coded transmission symbol (Stage 2 output, Cycle N+2) |
| `encoded_valid` | Output | 1 | Control | Stage 2 output valid flag (Cycle N+2) |
| `rd_out` | Output | 1 | Status | Running disparity after symbol (0 = RD-, 1 = RD+, Cycle N+2) |

---

## 4. Pipeline Latency Specification

The top-level PHY TX datapath operates as a synchronous 2-stage pipeline with **EXACTLY 2 clock cycles deterministic latency**:

$$\text{Latency} = 2 \text{ Clock Cycles}$$

### Cycle-by-Cycle Pipeline State Table
| Cycle | Top-Level Input Accepted | Stage 1 Output Available (`scrambled_*`) | Stage 2 Output Available (`encoded_*`, `rd_out`) |
|-------|--------------------------|------------------------------------------|--------------------------------------------------|
| **$N$** | Transaction $A$ (`data_in[A]`, `data_valid[A]`, `is_control[A]`, `com[A]`) | Processing Transaction $A-1$ | Processing Transaction $A-2$ |
| **$N+1$** | Transaction $B$ (`data_in[B]`, ...) | **`scrambled_byte[A]`**, **`scrambled_valid[A]`** | Processing Transaction $A-1$ |
| **$N+2$** | Transaction $C$ (`data_in[C]`, ...) | `scrambled_byte[B]`, `scrambled_valid[B]` | **`encoded_symbol[A]`**, **`encoded_valid[A]`**, **`rd_out[A]`** |

---

## 5. Valid Signal Propagation & Alignment
- **Stage 1 Alignment:** At Cycle $N+1$, `scrambled_valid` is high if and only if `data_valid` was high at Cycle $N$. `scrambled_byte` contains the scrambled output for `data_in[N]`.
- **Stage 2 Alignment:** At Cycle $N+2$, `encoded_valid` is high if and only if `data_valid` was high at Cycle $N$. `encoded_symbol` contains the 10-bit symbol for `data_in[N]`.
- **Idle Suppression:** When `data_valid = 0` at Cycle $N$, `scrambled_valid` evaluates to `0` at Cycle $N+1$, and `encoded_valid` evaluates to `0` at Cycle $N+2$. Outputs `scrambled_byte` and `encoded_symbol` are cleared to `0`.

---

## 6. LFSR Scrambler Specification (`scrambler_byte.v`)
- **LFSR Width:** 16-bit shift register (`lfsr`).
- **Generator Polynomial:** $G(X) = X^{16} + X^5 + X^4 + X^3 + 1$.
- **Feedback Tap Equation:** `lfsr[15] ^ lfsr[4] ^ lfsr[3] ^ lfsr[2]`.
- **PRBS Seed Initialization:** Reset initializes `lfsr <= 16'hFFFF`.
- **Bit Ordering & Advance:** Processed LSB-first ($i=0 \dots 7$).
  $$\text{scrambled}[i] = \text{data\_in}[i] \oplus \text{LFSR}[15]$$
  LFSR advances 8 shifts per byte when `data_valid && com && !is_control`.
- **Control & COM Bypass:** When `is_control = 1` or `com = 0`, data passes through unscrambled (`data_out <= data_in`) and the LFSR register state is frozen.

---

## 7. 8b/10b Line Code Specification (`encoder_8b10b.v`)
- **Sub-block Slicing:**
  - 5-bit sub-block: $e5 = \text{din}[4:0]$ ($E D C B A$)
  - 3-bit sub-block: $e3 = \text{din}[7:5]$ ($H G F$)
- **Intermediate Disparity Propagation (`rd_mid`):** 5b/6b lookup table uses current running disparity `current_rd` to compute 6-bit code `code6` and intermediate disparity `rd_mid`. The 3b/4b lookup table evaluates 4-bit code `code4` using `rd_mid` to guarantee valid line code balance.

---

## 8. Control Symbol (K-Code) Support
The baseline encoder supports the standard 12 8b/10b K-codes:

| Symbol Name | 8-bit Hex Byte | 5-bit ($e5$) | 3-bit ($e3$) | 10-bit RD- (`001111...`) | 10-bit RD+ (`110000...`) | Function |
|-------------|----------------|--------------|--------------|--------------------------|--------------------------|----------|
| **K28.0** | `0x1C` | `28` (`11100`) | `0` (`000`) | `001111 0100` | `110000 1011` | Control character |
| **K28.1** | `0x3C` | `28` (`11100`) | `1` (`001`) | `001111 1001` | `110000 0110` | Control character |
| **K28.2** | `0x5C` | `28` (`11100`) | `2` (`010`) | `001111 0101` | `110000 1010` | Control character |
| **K28.3** | `0x7C` | `28` (`11100`) | `3` (`011`) | `001111 0011` | `110000 1100` | Control character |
| **K28.4** | `0x9C` | `28` (`11100`) | `4` (`100`) | `001111 0010` | `110000 1101` | Control character |
| **K28.5** | `0xBC` | `28` (`11100`) | `5` (`101`) | `001111 1010` | `110000 0101` | COM / Comma Alignment |
| **K28.6** | `0xDC` | `28` (`11100`) | `6` (`110`) | `001111 0110` | `110000 1001` | Control character |
| **K28.7** | `0xFC` | `28` (`11100`) | `7` (`111`) | `001111 0111` | `110000 1000` | Control character |
| **K23.7** | `0xF7` | `23` (`10111`) | `7` (`111`) | `111010 0111` | `000101 1000` | Control character |
| **K27.7** | `0xFB` | `27` (`11011`) | `7` (`111`) | `110110 0111` | `001001 1000` | Control character |
| **K29.7** | `0xFD` | `29` (`11101`) | `7` (`111`) | `101110 0111` | `010001 1000` | Control character |
| **K30.7** | `0xFE` | `30` (`11110`) | `7` (`111`) | `011110 0111` | `100001 1000` | Control character |

---

## 9. Running Disparity Specification (`rd_out`)
- **Initial State:** On reset (`!rst_n`), running disparity is initialized to `1'b0` (RD-).
- **Update Rule:** Net disparity of the 10-bit symbol (`full_code`) is computed.
  - If ones > zeros: `next_rd = 1'b1` (RD+)
  - If ones < zeros: `next_rd = 1'b0` (RD-)
  - If ones == zeros: `next_rd = rd_mid`
- **Output Alignment:** `rd_out` outputs the running disparity resulting after the current symbol is encoded at Cycle $N+2$.

---

## 10. Reset Specification (`rst_n`)
- **Polarity:** Active-low asynchronous reset (`rst_n`).
- **Internal Register States During Reset:**
  - `lfsr <= 16'hFFFF`
  - `current_rd <= 1'b0`
  - `data_out <= 8'h00`, `valid_out <= 1'b0`, `is_control_out <= 1'b0`
  - `dout <= 10'd0`, `dout_valid <= 1'b0`, `rd_out <= 1'b0`
- **Reset Release:** Outputs remain suppressed (`valid=0`) until valid input data arrives on clock edges following reset release.

---

## 11. Verification Summary
- **Testbench Environment:** Self-checking Vivado `xsim` testbench (`tb_phy_tx.v`) with independent reference models for LFSR scrambler and 8b/10b encoder.
- **Transactions Tested:** **1,347 transactions** with **0 scoreboard errors**.
- **Coverage:** **100.0% coverage** across 256/256 data bytes, 12/12 K-codes, RD- ↔ RD+ transitions, Control ↔ Data mode switches, multi-cycle idle gaps, and reset scenarios.
- **Vivado Synthesis:** Verified clean synthesis targeting `xc7z020clg484-1` (0 errors, 0 latches, 73 LUTs, 38 FFs).

---

## 12. Current Limitations & Scope Scoping
- **Digital Datapath Scope:** Covers digital TX path up to 10-bit parallel line-coded symbols (`encoded_symbol`).
- **Exclusions:** Does NOT include Link Training and Status State Machine (LTSSM), USB 3.0 packet framing, PMA analog drivers, GT transceivers, or 5-Gbps serial clock recovery circuits.
