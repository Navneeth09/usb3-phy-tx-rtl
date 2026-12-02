# USB 3.0 PHY RX Datapath Interface Specification

**Baseline Version:** `PHASE_1_RX_SPEC_FROZEN`  
**Target Device:** Xilinx Zynq-7000 SoC (`xc7z020clg484-1` / Avnet ZedBoard)  
**EDA Toolchain:** Xilinx Vivado v2024.2  
**Top Module:** `phy_rx_top`  

---

## 1. Purpose
This specification documents the formal hardware interface, pipeline timing contract, running disparity tracking rules, 8b/10b line-decoding contracts, PRBS-16 descrambling rules, error signaling contracts, and reset contracts for the **USB 3.0 Physical Layer (PHY) Receiver Datapath**. This specification forms the exact mathematical and logical inverse of the frozen baseline TX PHY datapath (`phy_tx_top`).

---

## 2. Block Diagram

```
                       USB 3.0 PHY RX DATAPATH PIPELINE
                      ==================================

 Top Input Ports:                                                     Top Output Ports:
  • clk                                                                • decoded_byte [7:0]
  • rst_n                                                              • decoded_valid
  • encoded_symbol [9:0]                                               • is_control
  • encoded_valid                                                      • decode_error
  • com                                                                • disparity_error

          ┌─────────────────────────────────────────────────────────┐
          │ Cycle N (Inputs Accepted)                               │
          │  encoded_symbol[N], encoded_valid[N], com[N]           │
          └────────────────────────────┬────────────────────────────┘
                                       │
                                       ▼
       ┌───────────────────────────────────────────────────────────────┐
       │ STAGE 1: 8b/10b Decoder & Disparity Check (decoder_10b8b.v)   │
       │  • Sub-block Un-slicing: code6 = sym[9:4], code4 = sym[3:0]    │
       │  • 10b -> 8b Inverse Lookup & K-code / D-code Classification    │
       │  • Invalid Symbol Detection (decode_error)                    │
       │  • Running Disparity Validation & Update (disparity_error)     │
       +───────────────────────────────┬───────────────────────────────+
                                       │
                                       ▼ (Cycle N+1 Registers)
          ┌─────────────────────────────────────────────────────────┐
          │ Stage 1 Outputs (Cycle N+1)                             │
          │  raw_byte[N], dec_valid[N], dec_is_ctrl[N],              │
          │  dec_err[N], disp_err[N]                                │
          └────────────────────────────┬────────────────────────────┘
                                       │
                                       ▼
       ┌───────────────────────────────────────────────────────────────┐
       │ STAGE 2: PRBS-16 Descrambler (descrambler_byte.v)             │
       │  • Polynomial: G(X) = X^16 + X^5 + X^4 + X^3 + 1               │
       │  • PRBS-16 Seed: 16'hFFFF                                     │
       │  • Descrambling: raw_byte[i] ^ LFSR[15] (LSB-first)            │
       │  • Control Bypass: Passes unscrambled when is_control=1/com=0  │
       │  • Error Propagation: Passes decode_error & disparity_error    │
       └───────────────────────────────┬───────────────────────────────┘
                                       │
                                       ▼ (Cycle N+2 Registers)
          ┌─────────────────────────────────────────────────────────┐
          │ Top Output Ports (Cycle N+2)                            │
          │  decoded_byte[N], decoded_valid[N], is_control[N],       │
          │  decode_error[N], disparity_error[N]                    │
          └─────────────────────────────────────────────────────────┘
```

---

## 3. Port Table

| Port Name | Direction | Width | Type | Description |
|-----------|-----------|-------|------|-------------|
| `clk` | Input | 1 | Clock | Global 100 MHz clock domain |
| `rst_n` | Input | 1 | Reset | Active-low asynchronous reset |
| `encoded_symbol` | Input | 10 | Data | 10-bit line-coded parallel input symbol |
| `encoded_valid` | Input | 1 | Control | High when `encoded_symbol` contains valid 10-bit data |
| `com` | Input | 1 | Control | Descrambler enable gate (1 = active descrambling, 0 = freeze LFSR) |
| `decoded_byte` | Output | 8 | Data | 8-bit recovered data byte or control character (Stage 2 output, Cycle N+2) |
| `decoded_valid` | Output | 1 | Control | High when `decoded_byte` contains valid output (Cycle N+2) |
| `is_control` | Output | 1 | Control | 0 = Data symbol (D-code), 1 = Control symbol (K-code) (Cycle N+2) |
| `decode_error` | Output | 1 | Error | High if received 10-bit symbol is invalid (Cycle N+2) |
| `disparity_error` | Output | 1 | Error | High if received 10-bit symbol violates running disparity (Cycle N+2) |

---

## 4. Pipeline Latency & End-to-End Contract

The top-level PHY RX datapath operates as a synchronous 2-stage pipeline with **EXACTLY 2 clock cycles deterministic latency**:

$$\text{RX Latency} = 2 \text{ Clock Cycles}$$

When coupled with the frozen 2-stage TX datapath, the complete integrated digital communication path achieves **EXACTLY 4 clock cycles deterministic end-to-end latency**:

$$\text{End-to-End Latency} = \text{TX Latency (2)} + \text{RX Latency (2)} = 4 \text{ Clock Cycles}$$

### Cycle-by-Cycle Pipeline State Table
| Cycle | TX Top Input Accepted | TX Output / RX Input Accepted (`encoded_symbol`) | RX Stage 1 Output Registered | RX Top Output Available (`decoded_byte`) |
|-------|-----------------------|--------------------------------------------------|------------------------------|------------------------------------------|
| **$N$** | Byte $A$ (`data_in[A]`) | Symbol $A-2$ | Intermediate $A-3$ | **`decoded_byte[A-4]`** |
| **$N+1$** | Byte $B$ (`data_in[B]`) | Symbol $A-1$ | Intermediate $A-2$ | `decoded_byte[A-3]` |
| **$N+2$** | Byte $C$ (`data_in[C]`) | **`encoded_symbol[A]`** | Intermediate $A-1$ | `decoded_byte[A-2]` |
| **$N+3$** | Byte $D$ (`data_in[D]`) | `encoded_symbol[B]` | **Intermediate $A$** | `decoded_byte[A-1]` |
| **$N+4$** | Byte $E$ (`data_in[E]`) | `encoded_symbol[C]` | Intermediate $B$ | **`decoded_byte[A]`** |

---

## 5. Valid Signal Propagation & Alignment
- **Stage 1 Alignment:** At Cycle $N+1$, `dec_valid` is high if and only if `encoded_valid` was high at Cycle $N$.
- **Stage 2 Alignment:** At Cycle $N+2$, `decoded_valid` is high if and only if `encoded_valid` was high at Cycle $N$.
- **Idle Suppression:** When `encoded_valid = 0` at Cycle $N$, `dec_valid` evaluates to `0` at Cycle $N+1$, and `decoded_valid` evaluates to `0` at Cycle $N+2$. Output `decoded_byte` is cleared to `8'h00`, and error flags (`decode_error`, `disparity_error`) evaluate to `0`.

---

## 6. 8b/10b Line Code Decoding Specification (`decoder_10b8b.v`)

- **Sub-block Un-slicing:**
  - 6-bit sub-block: $\text{code6} = \text{encoded\_symbol}[9:4]$ ($a b c d e i$)
  - 4-bit sub-block: $\text{code4} = \text{encoded\_symbol}[3:0]$ ($f g h j$)
- **Symbol Classification:**
  - Control characters (K-codes) are identified either by $\text{code6} \in \{6'b001111, 6'b110000\}$ (for K28.0..K28.7) or by unique $(\text{code6}, \text{code4})$ pairs for K23.7, K27.7, K29.7, K30.7.
  - Data characters (D-codes) are mapped to $e5 = \text{din}[4:0]$ and $e3 = \text{din}[7:5]$ to reconstruct $\text{din}[7:0] = \{e3, e5\}$.
- **Invalid Symbol Detection (`decode_error`):**
  - If a received 10-bit symbol does not correspond to any valid 8b/10b code-group for either RD- or RD+, `decode_error` is asserted high at output.

---

## 7. Running Disparity Tracking & Validation Specification

- **Initial State:** On reset (`!rst_n`), RX running disparity is initialized to `1'b0` (RD-).
- **Disparity Validation (`disparity_error`):**
  - The expected disparity of the incoming symbol is checked against the current RX running disparity state (`rx_rd`).
  - If the symbol is valid only under the opposite disparity state, `disparity_error` is asserted high at output.
- **RD State Update Rule:**
  - Net disparity $\text{disp} = \text{ones}(\text{symbol}) - \text{zeros}(\text{symbol})$.
  - If $\text{disp} > 0$: $\text{next\_rx\_rd} = 1'b1$ (RD+).
  - If $\text{disp} < 0$: $\text{next\_rx\_rd} = 1'b0$ (RD-).
  - If $\text{disp} == 0$: $\text{next\_rx\_rd} = \text{rd\_mid}$.
  - If `disparity_error` occurs, `rx_rd` updates to the disparity implied by the received symbol to resynchronize tracking.
  - If `decode_error` occurs, `rx_rd` holds its current state.

---

## 8. PRBS-16 Descrambler Specification (`descrambler_byte.v`)

- **LFSR Width:** 16-bit shift register (`lfsr`).
- **Generator Polynomial:** $G(X) = X^{16} + X^5 + X^4 + X^3 + 1$.
- **Feedback Tap Equation:** `lfsr[15] ^ lfsr[4] ^ lfsr[3] ^ lfsr[2]`.
- **PRBS Seed Initialization:** Reset initializes `lfsr <= 16'hFFFF`.
- **Bit Processing & Advance:** Processed LSB-first ($i=0 \dots 7$).
  $$\text{decoded\_byte}[i] = \text{raw\_byte}[i] \oplus \text{LFSR}[15]$$
  LFSR advances 8 shifts per byte when `encoded_valid && com && !is_control`.
- **Control & COM Bypass:** When `is_control = 1` or `com = 0`, byte passes through descrambler unscrambled (`decoded_byte <= raw_byte`) and the LFSR register state is frozen.

---

## 9. Reset Specification (`rst_n`)

- **Polarity:** Active-low asynchronous reset (`rst_n`).
- **Internal Register States During Reset:**
  - `lfsr <= 16'hFFFF`
  - `rx_rd <= 1'b0` (RD-)
  - `raw_byte <= 8'h00`, `dec_valid <= 1'b0`, `dec_is_control <= 1'b0`, `dec_error <= 1'b0`, `disp_error <= 1'b0`
  - `decoded_byte <= 8'h00`, `decoded_valid <= 1'b0`, `is_control <= 1'b0`, `decode_error <= 1'b0`, `disparity_error <= 1'b0`
- **Reset Release:** Outputs remain suppressed (`valid=0`) until valid input symbols arrive on clock edges following reset release.

---

## 10. Design Freeze & Compatibility Statement
This specification strictly matches the actual implementation of `phy_tx_top.v`, `scrambler_byte.v`, and `encoder_8b10b.v`. No modifications to the existing TX codebase are required or permitted.
