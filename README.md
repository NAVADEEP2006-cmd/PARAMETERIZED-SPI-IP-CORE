# Parameterized SPI IP Core — Digilent PYNQ-Z2 (`xc7z020clg400-1`)

[![CI](https://github.com/NAVADEEP2006-cmd/PARAMETERIZED-SPI-IP-CORE/actions/workflows/spi-ci.yml/badge.svg)](https://github.com/NAVADEEP2006-cmd/PARAMETERIZED-SPI-IP-CORE/actions/workflows/spi-ci.yml)

A synthesizable, vendor-independent **SystemVerilog Parameterized SPI Master/Slave IP Core** with a dedicated **Digilent PYNQ-Z2** (AMD/Xilinx Zynq-7020, `xc7z020clg400-1`) board demonstration wrapper (`spi_pynq_z2_top`).

> [!IMPORTANT]
> **Scope Distinction — Generic SPI IP Core vs. Intended Sensor Application**
> - **Implemented & Simulation Verified:** Generic, parameterized SPI Master/Slave IP core (`rtl/`), loopback verification wrapper (`spi_pad_wrapper`), and PYNQ-Z2 board demonstration top (`spi_pynq_z2_top`).
> - **FPGA Implemented (Routed Reports & Bitstream Present):** AMD Vivado 2025.2 synthesis, implementation, timing, DRC, and I/O reports for `spi_pynq_z2_top` on `xc7z020clg400-1` are committed under [`reports/`](reports/), and a bitstream artifact ([`spi_pynq_z2_top.bit`](spi_pynq_z2_top.bit)) is present in the repository.
> - **Intended Mini-Project Peripherals (Not Yet Integrated):** **NFC module** and **BMP280 pressure sensor**. Specific sensor drivers, physical wiring validation, and on-board hardware testing are **pending** and are **not** yet implemented in RTL.

---

## 1. Project Overview

This project implements a modular, fully synchronous Serial Peripheral Interface (SPI) IP core in SystemVerilog targeting the **Digilent PYNQ-Z2** development board using **AMD Vivado 2025.2**.

The design separates:
1. **Reusable SPI IP Core** (`spi_master_top`, `spi_master`, `spi_slave_top`, `spi_slave`) — pure synchronous digital RTL with compile-time parameterization across SPI mode, word width, clock divider, bit ordering, chip-select count, and optional hardware telemetry counters.
2. **Board Demonstration Wrapper** (`spi_pynq_z2_top`) — maps the SPI master onto physical PYNQ-Z2 clocks, pushbuttons, slide switches, status LEDs, and Pmod B pins for standalone PL verification.
3. **Intended Sensor Application** — future integration of an **NFC module** and a **BMP280 pressure sensor** on top of the verified serial interface.

For detailed background, see [`docs/PROJECT_OVERVIEW.md`](docs/PROJECT_OVERVIEW.md).

---

## 2. Problem Statement

Conventional microcontroller SPI peripherals and basic RTL SPI examples frequently suffer from:
- Hardcoded 8-bit frame widths and SPI Mode 0 only (`CPOL = 0`, `CPHA = 0`).
- Derived or gated serial clocks (`sclk`) used directly as flip-flop clocks, creating clock-tree and metastability hazards in FPGAs.
- Unverified edge cases such as mid-transaction synchronous reset, glitchy chip-select transitions, and out-of-bounds slave selection.
- Vendor lock-in to bus-specific IP wrappers (e.g., AXI-only blocks) that add unnecessary resource overhead for lightweight mini-project and embedded designs.

---

## 3. Objectives

1. Design a clean, modular, **synthesizable SystemVerilog SPI Master and Slave IP core** with zero inferred latches and single-clock-domain operation.
2. Support **SPI Modes 0–3**, **parameterized data width** ($W \ge 1$), **configurable clock divider** ($D$), **MSB/LSB-first ordering**, and **multi-slave chip-select decoding** (`NUM_SLAVES >= 1`).
3. Verify sub-blocks, full-duplex master-slave loopback, and board-level wrapper behavior with automated self-checking testbenches and GitHub Actions CI.
4. Synthesize, place, route, and analyze timing/DRC/utilization on the **Digilent PYNQ-Z2 (`xc7z020clg400-1`)** in **AMD Vivado 2025.2**.
5. Provide accurate, reproducible hardware integration documentation preparing the platform for the intended **NFC module** and **BMP280 pressure sensor** mini-project peripherals.

---

## 4. Hardware Architecture

```mermaid
flowchart TD
    subgraph Host ["PYNQ-Z2 Board Controls (Bank 35)"]
        CLK["sysclk (H16, 125 MHz)"]
        RST["reset_btn (BTN0, D19)"]
        STR["start_btn (BTN1, D20)"]
        SW["sw_slave_sel[1:0] (SW0/SW1, M20/M19)"]
    end

    subgraph Top ["spi_pynq_z2_top.sv"]
        SYNC["2-Stage Synchronizers, Debouncer & Pattern Gen"]
        MST["spi_master_top.sv\n(DATA_WIDTH=8, DIV=15, MODE=0, NUM_SLAVES=4)"]
        LED["LED Pulse Stretchers"]
    end

    subgraph Outputs ["Status LEDs & Pmod B Header JB"]
        LEDS["LD0-LD1 (Bank 34), LD2-LD3 (Bank 35)"]
        PMOD["Pmod B (Bank 34, LVCMOS33)\nCS_n[3:0], MOSI, MISO*, SCLK"]
    end

    subgraph Planned ["Intended Peripherals (Pending)"]
        NFC["NFC Module\n(Exact model & interface TBD)"]
        BMP["BMP280 Pressure Sensor\n(Supports SPI and I2C; wiring TBD)"]
    end

    CLK --> SYNC
    RST --> SYNC
    STR --> SYNC
    SW --> SYNC
    SYNC --> MST
    MST --> LED
    LED --> LEDS
    MST --> PMOD
    PMOD -. "Proposed / Pending" .-> NFC
    PMOD -. "Proposed / Pending" .-> BMP
```

> \*`pad_miso` is declared and pin-constrained on `T11` with an internal `PULLUP`, but `rx_data_wire` is currently unused inside `spi_pynq_z2_top.sv`. Vivado therefore trims the `pad_miso` input buffer during synthesis (16 assigned user I/O pins in [`reports/impl_io.rpt`](reports/impl_io.rpt), 15 active bonded IOBs in [`reports/impl_utilization.rpt`](reports/impl_utilization.rpt)).

See [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) and [`docs/HARDWARE_INTEGRATION.md`](docs/HARDWARE_INTEGRATION.md) for full details.

---

## 5. PYNQ-Z2 Specifications

| Parameter | Value |
| :--- | :--- |
| **Development Board** | Digilent / TUL PYNQ-Z2 |
| **SoC / FPGA Part** | AMD/Xilinx Zynq-7020 (`xc7z020clg400-1`, Speed Grade `-1`) |
| **Package** | CLG400 |
| **PL Logic Resources** | 53,200 Slice LUTs, 106,400 Slice Registers, 140 Block RAM Tiles, 220 DSPs |
| **PL Reference Clock** | 125.000 MHz single-ended on `H16` (from Realtek RTL8211E-VL PHY `U5`, pin 46, `CLK125`) |
| **PL I/O Standard Used** | `LVCMOS33` (Bank 34 & Bank 35, `VCCO = 3.3V`) |
| **Expansion Header Used** | Pmod B (`JB`), Bank 34 |
| **Available PL User I/O** | 125 bonded IOBs |

---

## 6. SPI Protocol Explanation

The **Serial Peripheral Interface (SPI)** is a synchronous, full-duplex, four-wire serial bus controlled by a single master:

| Signal | Direction (from Master) | Function |
| :--- | :---: | :--- |
| `SCLK` | Output | Serial clock generated by the master; idle state set by `CPOL`. |
| `MOSI` | Output | Master-Out Slave-In serial data line. |
| `MISO` | Input | Master-In Slave-Out serial data line (sampled through synchronizer). |
| `CS_n` | Output (Active-Low) | Individual peripheral select line; one line low during transfer. |

---

## 7. SPI Master Architecture

Implemented in [`rtl/master/spi_master.sv`](rtl/master/spi_master.sv) and wrapped by [`rtl/master/spi_master_top.sv`](rtl/master/spi_master_top.sv):

- **`spi_master_fsm`**: 5-state Moore FSM (`S_IDLE` → `S_SELECT` → `S_TRANSFER` → `S_DESELECT` → `S_DONE` → `S_IDLE`).
- **`spi_clock_gen`**: Synchronous modulo-$D$ divider producing `sclk`, `tick`, `lead_edge`, and `trail_edge` strobes (no combinational clock gating).
- **`spi_bit_counter`**: Tracks transferred bits across parameterized `DATA_WIDTH`.
- **`spi_tx_shift`**: Registered serializer supporting `CPHA = 0` preloading, MSB-first, and LSB-first shifts.
- **`spi_rx_shift`**: Deserializer capturing synchronized MISO data (`miso_s`).
- **`spi_cs_ctrl`**: Registered 1-hot active-low chip-select decoder latching `slave_select` at transaction accept.
- **`spi_perf_counters`** (optional, `ENABLE_PERF`): 32-bit telemetry counters for transaction count, bits transferred, busy/total cycles, last latency, active SCLK cycles, and rejected starts.

In `spi_pynq_z2_top.sv`:
- `DATA_WIDTH = 8`, `CLOCK_DIVIDER = 15`, `SPI_MODE = 0`, `NUM_SLAVES = 4`, `LSB_FIRST = 0`, `ENABLE_PERF = 0`.
- `SCLK = 125 MHz / (2 × 15) = 4.167 MHz`.
- Transmit payload resets to `0xA5` and increments by 1 on each debounced `BTN1` press (first transfer transmits `0xA6`).

---

## 8. SPI Slave Architecture

Implemented in [`rtl/slave/spi_slave.sv`](rtl/slave/spi_slave.sv) and [`rtl/slave/spi_slave_top.sv`](rtl/slave/spi_slave_top.sv):

- Treats external `sclk`, `mosi`, and `cs_n` as asynchronous inputs sampled by multi-stage flip-flop synchronizers (`SLAVE_SYNC_STAGES >= 2`) in the slave's local clock domain `clk`.
- Avoids using external `sclk` as a clock tree input.
- Requires oversampling: $f_{clk\_slave} \ge 4 \times f_{sclk}$ (and loopback divider $D \ge \text{MISO\_SYNC\_STAGES} + 4$).
- Detects truncated or overrun frames via `frame_error` on `cs_n` deassertion.
- Provides `miso_o` / `miso_oe` and tri-state `pad_miso` control in `spi_slave_top`.

---

## 9. SystemVerilog Module Structure

| Module | File | Role |
| :--- | :--- | :--- |
| `spi_pkg` | [`rtl/common/spi_pkg.sv`](rtl/common/spi_pkg.sv) | Shared constant functions (`clog2_safe`, `spi_cpol`, `spi_cpha`, timing/divider formulas) |
| `spi_pad_wrapper` | [`rtl/common/spi_pad_wrapper.sv`](rtl/common/spi_pad_wrapper.sv) | Verification & pad-level loopback wrapper (274 ports; simulation/OOC only) |
| `spi_pynq_z2_top` | [`rtl/board/spi_pynq_z2_top.sv`](rtl/board/spi_pynq_z2_top.sv) | Digilent PYNQ-Z2 physical demonstration wrapper (16 user I/O ports) |
| `spi_master_top` | [`rtl/master/spi_master_top.sv`](rtl/master/spi_master_top.sv) | Reusable parameterized master top with optional telemetry counters |
| `spi_master` | [`rtl/master/spi_master.sv`](rtl/master/spi_master.sv) | Core master integrating FSM, clock gen, shift regs, bit counter, CS ctrl |
| `spi_master_fsm` | [`rtl/master/spi_master_fsm.sv`](rtl/master/spi_master_fsm.sv) | 5-state Moore transaction controller |
| `spi_clock_gen` | [`rtl/master/spi_clock_gen.sv`](rtl/master/spi_clock_gen.sv) | Synchronous clock divider & edge strobe generator |
| `spi_bit_counter` | [`rtl/master/spi_bit_counter.sv`](rtl/master/spi_bit_counter.sv) | Parameterized word bit counter |
| `spi_tx_shift` | [`rtl/master/spi_tx_shift.sv`](rtl/master/spi_tx_shift.sv) | Registered TX serializer |
| `spi_rx_shift` | [`rtl/master/spi_rx_shift.sv`](rtl/master/spi_rx_shift.sv) | RX deserializer & holding register |
| `spi_cs_ctrl` | [`rtl/master/spi_cs_ctrl.sv`](rtl/master/spi_cs_ctrl.sv) | Registered active-low 1-hot CS decoder |
| `spi_perf_counters` | [`rtl/master/spi_perf_counters.sv`](rtl/master/spi_perf_counters.sv) | Optional 32-bit performance/diagnostic counters |
| `spi_top` | [`rtl/master/spi_top.sv`](rtl/master/spi_top.sv) | Convenience master wrapper |
| `spi_slave_top` | [`rtl/slave/spi_slave_top.sv`](rtl/slave/spi_slave_top.sv) | Slave wrapper with tri-state `pad_miso` |
| `spi_slave` | [`rtl/slave/spi_slave.sv`](rtl/slave/spi_slave.sv) | Oversampled synchronous SPI slave core |

---

## 10. SPI Operating Modes

| Mode | `CPOL` | `CPHA` | SCLK Idle | Leading Edge | Trailing Edge | Sample Edge | Shift Edge |
| :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **0** | 0 | 0 | Low (`0`) | Rising | Falling | Leading (Rising) | Trailing (Falling) |
| **1** | 0 | 1 | Low (`0`) | Rising | Falling | Trailing (Falling) | Leading (Rising) |
| **2** | 1 | 0 | High (`1`) | Falling | Rising | Leading (Falling) | Trailing (Rising) |
| **3** | 1 | 1 | High (`1`) | Falling | Rising | Trailing (Rising) | Leading (Falling) |

---

## 11. Data-Width Parameterization

`DATA_WIDTH` ($W$) is a compile-time parameter supporting arbitrary widths $W \ge 1$.
- Verified in integration simulation (`tb/integration/spi_tb.sv`) for **1-bit**, **8-bit**, **16-bit**, and **32-bit** words.
- `LSB_FIRST` selects MSB-first (`1'b0`) or LSB-first (`1'b1`) serialization without duplicating datapath logic.

---

## 12. Multi-Slave Selection

- `NUM_SLAVES` parameterizes the width of the active-low `cs_n[NUM_SLAVES-1:0]` bus.
- `slave_select` width is safely sized via `spi_pkg::clog2_safe(NUM_SLAVES)`.
- Out-of-bounds `slave_select >= NUM_SLAVES` requests are rejected, asserting both `error` and `select_error` without toggling `sclk` or asserting any `cs_n` line.
- On the PYNQ-Z2 demonstration top, `NUM_SLAVES = 4` is selected by onboard slide switches `SW[1:0]`.

---

## 13. PYNQ-Z2 Pin Mapping

All pin assignments below match [`constraints/pynq_z2/pynq_z2_pins.xdc`](constraints/pynq_z2/pynq_z2_pins.xdc) and [`reports/impl_io.rpt`](reports/impl_io.rpt) (all `LVCMOS33`):

| Port | Direction | Package Pin | Bank | Board Resource | Notes |
| :--- | :---: | :---: | :---: | :--- | :--- |
| `sysclk` | Input | `H16` | 35 | 125 MHz PL Reference Clock | `create_clock` 8.000 ns period |
| `reset_btn` | Input | `D19` | 35 | Pushbutton `BTN0` | Active-high synchronous reset |
| `start_btn` | Input | `D20` | 35 | Pushbutton `BTN1` | Debounced transaction trigger |
| `sw_slave_sel[0]` | Input | `M20` | 35 | Slide Switch `SW0` | Slave select bit 0 |
| `sw_slave_sel[1]` | Input | `M19` | 35 | Slide Switch `SW1` | Slave select bit 1 |
| `pad_cs_n[0]` | Output | `W14` | 34 | Pmod B Pin 1 (`JB1_P`) | 8 mA, `SLOW` |
| `pad_mosi` | Output | `Y14` | 34 | Pmod B Pin 2 (`JB1_N`) | 8 mA, `SLOW` |
| `pad_miso` | Input | `T11` | 34 | Pmod B Pin 3 (`JB2_P`) | Internal `PULLUP`; trimmed in current demo top (unused `rx_data`) |
| `pad_sclk` | Output | `T10` | 34 | Pmod B Pin 4 (`JB2_N`) | 8 mA, `SLOW` |
| `pad_cs_n[1]` | Output | `V16` | 34 | Pmod B Pin 7 (`JB3_P`) | 8 mA, `SLOW` |
| `pad_cs_n[2]` | Output | `W16` | 34 | Pmod B Pin 8 (`JB3_N`) | 8 mA, `SLOW` |
| `pad_cs_n[3]` | Output | `V12` | 34 | Pmod B Pin 9 (`JB4_P`) | 8 mA, `SLOW` |
| `led_busy` | Output | `R14` | 34 | `LD0` (Core Busy) | 4 mA, `SLOW` |
| `led_done` | Output | `P14` | 34 | `LD1` (Transfer Done) | 4 mA, `SLOW`, stretched ~100 ms |
| `led_error` | Output | `N16` | 35 | `LD2` (Error / Reject) | 4 mA, `SLOW`, stretched ~250 ms |
| `led_active` | Output | `M14` | 35 | `LD3` (Transfer Active) | 4 mA, `SLOW` |

> [!NOTE]
> `pynq_z2_pins.xdc` is the active constraint file for full-board builds (`spi_pynq_z2_top`). [`constraints/pynq_z2/pynq_z2_timing.xdc`](constraints/pynq_z2/pynq_z2_timing.xdc) defines a 50 MHz (`20.000 ns`) clock on port `clk` solely for Out-of-Context (OOC) IP synthesis of `spi_master_top` / `spi_pad_wrapper`.

---

## 14. Simulation Methodology

Automated verification is orchestrated by [`sim/run_sim.py`](sim/run_sim.py) and executed in GitHub Actions ([`.github/workflows/spi-ci.yml`](.github/workflows/spi-ci.yml)):

- **Linting:** Verilator (`--lint-only -Wall -sv`) on RTL, board top, and testbenches.
- **Unit Testbenches (`tb/unit/`):** Five targeted Icarus Verilog testbenches covering `spi_clock_gen`, `spi_bit_counter`, `spi_cs_ctrl`, `spi_tx_shift`/`spi_rx_shift`, and `spi_master_fsm`.
- **Integration Testbench (`tb/integration/spi_tb.sv`):** 16 named suites (57 static `check_result` call sites, 74 runtime assertions) run with both Icarus Verilog and Verilator (`--binary --timing --trace`).
- **Board-Top Testbench (`tb/board/tb_spi_pynq_z2_top.sv`):** 7 test groups (41 runtime assertions) validating reset, debounce glitch rejection, single-trigger on held button, `SW[1:0]` CS decode, MOSI payload progression, LED stretching, and SPI bus idle/active timing.

---

## 15. Simulation Results

GitHub Actions workflow [`Parameterized SPI IP CI`](https://github.com/NAVADEEP2006-cmd/PARAMETERIZED-SPI-IP-CORE/actions/workflows/spi-ci.yml) on commit `a65ce57` (`main`, 2026-12-26) **passed all jobs**:
- `verilator-lint` — **Success**
- `unit-tests` (5 unit testbenches) — **Success**
- `integration-iverilog` (16 suites, 74 runtime checks documented in [`docs/IMPLEMENTATION_STATUS.md`](docs/IMPLEMENTATION_STATUS.md)) — **Success**
- `board-top-iverilog` (7 test groups, 41 runtime checks documented in [`docs/IMPLEMENTATION_STATUS.md`](docs/IMPLEMENTATION_STATUS.md)) — **Success**
- `simulation-verilator` — **Success**

> *Note:* In the documentation-update environment where this README was revised, `iverilog`, `vvp`, `verilator`, and `vivado` were not installed locally, so simulations were not re-executed locally in that session. See [`docs/VERIFICATION_PLAN.md`](docs/VERIFICATION_PLAN.md) for the complete test matrix.

---

## 16. Vivado Synthesis Results

Source: [`reports/synth_utilization.rpt`](reports/synth_utilization.rpt) & [`reports/synth_timing_summary.rpt`](reports/synth_timing_summary.rpt)
(Vivado v2025.2, `spi_pynq_z2_top`, `xc7z020clg400-1`, `sysclk` = 125.000 MHz / 8.000 ns)

| Metric | Value |
| :--- | :--- |
| **Design State** | Synthesized |
| **Slice LUTs** | 128 / 53,200 (0.24%) |
| **Slice Registers (Flip-Flops)** | 126 / 106,400 (0.12%) |
| **Latches** | 0 |
| **Block RAM / DSP** | 0 / 0 |
| **Bonded IOB** | 15 / 125 (12.00%) |
| **WNS / TNS (Setup)** | +3.291 ns / 0.000 ns (0 / 312 failing endpoints) |
| **WHS / THS (Hold)** | +0.070 ns / 0.000 ns (0 / 312 failing endpoints) |
| **WPWS / TPWS (Pulse Width)** | +3.500 ns / 0.000 ns (0 / 127 failing endpoints) |

---

## 17. Vivado Implementation Results

Source: [`reports/impl_timing_summary.rpt`](reports/impl_timing_summary.rpt), [`reports/impl_clocks.rpt`](reports/impl_clocks.rpt), [`reports/impl_check_timing.rpt`](reports/impl_check_timing.rpt), [`reports/impl_drc.rpt`](reports/impl_drc.rpt)
(Vivado v2025.2, `spi_pynq_z2_top`, `xc7z020clg400-1`, Design State: **Routed**)

| Timing / Implementation Metric | Value |
| :--- | :--- |
| **Clock Constraint** | `sysclk` — 8.000 ns period (125.000 MHz) |
| **Worst Negative Slack (WNS)** | **+3.242 ns** |
| **Total Negative Slack (TNS)** | **0.000 ns** |
| **Failing Setup Endpoints** | **0 / 312** |
| **Worst Hold Slack (WHS)** | **+0.039 ns** |
| **Total Hold Slack (THS)** | **0.000 ns** |
| **Failing Hold Endpoints** | **0 / 312** |
| **Worst Pulse Width Slack (WPWS)** | **+3.500 ns** (0 / 127 failing) |
| **Unconstrained Internal Endpoints** | 0 |
| **Combinational / Latch Loops** | 0 |
| **Constraint Summary** | All user-specified timing constraints are met |

### Known Warnings (Preserved Honestly)

1. **`TIMING-18` (14 warnings — Missing input/output delay):** Reported in [`reports/impl_timing_summary.rpt`](reports/impl_timing_summary.rpt) and [`reports/impl_check_timing.rpt`](reports/impl_check_timing.rpt):
   - **4 inputs without input delay:** `reset_btn`, `start_btn`, `sw_slave_sel[0]`, `sw_slave_sel[1]` (human-operated asynchronous board inputs, synchronized by 2-stage flip-flop chains inside `spi_pynq_z2_top`).
   - **10 outputs without output delay:** `led_active`, `led_busy`, `led_done`, `led_error` (human-visible LEDs), and `pad_cs_n[0..3]`, `pad_mosi`, `pad_sclk` (external SPI bus whose timing budgets depend on the final attached NFC/BMP280 modules and wiring).
   - No arbitrary external delay constraints were fabricated.
2. **`ZPS7-1` (1 DRC warning — PS7 block required):** Reported in [`reports/impl_drc.rpt`](reports/impl_drc.rpt):
   - *"The PS7 cell must be used in this Zynq design in order to enable correct default configuration."*
   - Occurs because `spi_pynq_z2_top` is a standalone PL-only design without a Zynq-7000 `PS7` Processing System instance. It is expected for standalone PL experimentation via JTAG; full SoC integration (PS/AXI/FCLK_CLK0) should instantiate `PS7`.

---

## 18. FPGA Resource Utilization

Post-route utilization from [`reports/impl_utilization.rpt`](reports/impl_utilization.rpt):

| Site Type | Used | Available | Utilization % |
| :--- | :---: | :---: | :---: |
| **Slice LUTs** | 128 | 53,200 | 0.24% |
| **Slice Registers (Flip-Flops)** | 126 | 106,400 | 0.12% |
| **Latches** | 0 | 106,400 | 0.00% |
| **Occupied Slices** | 50 | 13,300 | 0.38% |
| **Block RAM Tile** | 0 | 140 | 0.00% |
| **DSPs** | 0 | 220 | 0.00% |
| **Bonded IOB** | 15 | 125 | 12.00% |
| **BUFGCTRL** | 1 | 32 | 3.13% |

*(Primitives: 118 `FDRE`, 8 `FDSE`, 59 `LUT1`, 30 `LUT4`, 22 `LUT6`, 21 `LUT2`, 20 `CARRY4`, 16 `LUT5`, 9 `LUT3`, 10 `OBUF`, 5 `IBUF`, 1 `BUFG`.)*

---

## 19. Hardware Implementation Status

| Component / Stage | Status | Evidence |
| :--- | :---: | :--- |
| **SPI Master & Slave RTL** | **Implemented & Simulation Verified** | `rtl/` + passing CI runs |
| **PYNQ-Z2 Board Demo Wrapper (`spi_pynq_z2_top`)** | **Simulation Verified & FPGA Implemented** | `tb_spi_pynq_z2_top.sv` (CI pass) + [`reports/`](reports/) |
| **Bitstream Artifact (`spi_pynq_z2_top.bit`)** | **Present in Repository** | 4,045,691 bytes committed in PR #17; exact source-to-bitstream rebuild should be re-run in Vivado if modified |
| **Physical PYNQ-Z2 Board Testing** | **Pending (Not Verified)** | No oscilloscope/logic-analyzer capture or board log in repository |
| **NFC Module Driver & Integration** | **Planned** | Exact module model and interface not yet selected/implemented |
| **BMP280 Sensor Driver & Integration** | **Planned** | Supports SPI and I2C; final interface and driver not yet selected/implemented |

Full breakdown: [`docs/IMPLEMENTATION_STATUS.md`](docs/IMPLEMENTATION_STATUS.md).

---

## 20. Intended NFC and BMP280 Integration

The intended mini-project peripherals are:
1. **NFC Module** — Exact module model is **not yet finalized** (do not assume MFRC522 or PN532). The required electrical interface (SPI, I2C, or UART) and protocol driver depend on the exact hardware module chosen.
2. **BMP280 Pressure Sensor** — The Bosch BMP280 natively supports both **SPI** and **I2C** interfaces. The final interface choice, chip-select/address wiring, and register-level driver are **pending**.

> [!NOTE]
> Neither the NFC module nor the BMP280 sensor has verified RTL drivers, pin-level wiring tests, or hardware test evidence in this repository yet. See [`docs/HARDWARE_INTEGRATION.md`](docs/HARDWARE_INTEGRATION.md) for voltage limits (`3.3V LVCMOS`), Pmod B pin availability, and proposed integration steps.

---

## 21. Current Limitations

- `rx_data` from `spi_master_top` is not consumed inside `spi_pynq_z2_top`, causing Vivado to optimize away `pad_miso` (`IBUF`) in the standalone demo build.
- No NFC or BMP280 sensor driver FSMs, initialization sequences, or data-readback logic are implemented yet.
- No `PS7` Processing System / AXI4-Lite interface is instantiated (`ZPS7-1` warning in PL-only build).
- External input/output delay constraints (`TIMING-18`) remain unspecified until target peripheral timing budgets are finalized.
- Physical bench testing on the PYNQ-Z2 board has not yet been documented.
- Autonomous Multi-Device Transaction Scheduler (`rtl/scheduler/`) is a planned extension only.

---

## 22. Future Enhancements

- Finalize the exact NFC module model and choose the BMP280 interface (SPI vs. I2C).
- Implement and verify protocol driver FSMs for both NFC and BMP280, consuming `rx_data` so `pad_miso` is retained and exercised.
- Add physical oscilloscope/logic-analyzer verification captures on Pmod B.
- Optionally integrate a Zynq `PS7` block with AXI4-Lite control registers (resolving `ZPS7-1` and enabling software control / UART logging).
- Implement the planned Multi-Device Transaction Scheduler ([`rtl/scheduler/README.md`](rtl/scheduler/README.md)).
- Add justified `set_input_delay` / `set_output_delay` constraints (or `set_false_path` for asynchronous human inputs) once peripheral timing specs are fixed.

---

## 23. Repository Folder Structure

```text
PARAMETERIZED-SPI-IP-CORE/
├── .github/workflows/spi-ci.yml      # GitHub Actions CI (Verilator + Icarus Verilog)
├── constraints/pynq_z2/
│   ├── pynq_z2_pins.xdc              # Active PYNQ-Z2 physical & 125 MHz clock constraints
│   └── pynq_z2_timing.xdc            # OOC 50 MHz timing constraint (disabled in full-board build)
├── docs/
│   ├── ARCHITECTURE.md               # Block diagrams, FSM, clock/slave/telemetry architecture
│   ├── DESIGN_SPECIFICATION.md       # Ports, parameters, reset/timing rules, cycle equations
│   ├── HARDWARE_INTEGRATION.md       # PYNQ-Z2, Pmod B, NFC/BMP280 integration guide & limitations
│   ├── IMPLEMENTATION_STATUS.md      # Evidence-based status matrix
│   ├── PROJECT_OVERVIEW.md           # Background, motivation, scope, applications
│   └── VERIFICATION_PLAN.md          # Test matrix, suite catalog, execution commands
├── reports/                          # Vivado 2025.2 synth & routed impl reports (xc7z020clg400-1)
├── rtl/
│   ├── board/spi_pynq_z2_top.sv      # PYNQ-Z2 physical demo wrapper
│   ├── common/                       # spi_pkg.sv, spi_pad_wrapper.sv
│   ├── master/                       # Master core, FSM, clkgen, shifts, bitcnt, cs_ctrl, perf
│   ├── scheduler/README.md           # Planned multi-device scheduler specification
│   └── slave/                        # Oversampled slave core & tri-state wrapper
├── scripts/
│   ├── fix_and_build_pynq_z2.tcl     # Reproducible Vivado 2025.2 build script
│   ├── program_pynq_z2.tcl           # JTAG programming script for PYNQ-Z2
│   ├── lint.ps1 / sim.ps1            # PowerShell helpers
│   └── vivado/run_vivado.tcl         # Batch Vivado simulation/build script
├── sim/                              # run_sim.py, Makefile, filelists, sim_main.cpp
├── tb/
│   ├── unit/                         # 5 modular unit testbenches
│   ├── integration/spi_tb.sv         # 16-suite integration testbench
│   └── board/tb_spi_pynq_z2_top.sv   # PYNQ-Z2 board-top testbench
├── SPI_IP.xpr & SPI_IP.srcs/         # AMD Vivado project & imported sources
├── spi_pynq_z2_top.bit               # Committed bitstream artifact (xc7z020clg400-1)
└── README.md                         # Project documentation entry point
```

> *Note on `.gitignore`:* Vivado caches (`*.cache/`, `*.runs/`, `*.sim/`, `*.log`, `*.jou`, `.Xil/`), `backup_original/`, `github_upload/`, and local simulation report folders (`reports/sim_xsim/`, `reports/sim_spi_tb/`) are ignored by Git and are not tracked in this repository.

---

## 24. Instructions to Reproduce Simulation and Vivado Implementation

### Run Automated Simulations (Requires Python 3, Icarus Verilog, Verilator)

```bash
python sim/run_sim.py lint          # Verilator RTL & testbench lint
python sim/run_sim.py unit          # 5 modular unit testbenches (Icarus Verilog)
python sim/run_sim.py integration   # 16-suite integration testbench (Icarus Verilog)
python sim/run_sim.py board         # PYNQ-Z2 board-top testbench (Icarus Verilog)
python sim/run_sim.py sim           # Verilator C++ binary simulation
```

### Run Vivado 2025.2 Synthesis, Implementation & Bitstream

```powershell
vivado -mode batch -source scripts/fix_and_build_pynq_z2.tcl -notrace
```

This configures `xc7z020clg400-1`, sets top module to `spi_pynq_z2_top`, enables `pynq_z2_pins.xdc` (disabling OOC `pynq_z2_timing.xdc`), runs synthesis and implementation through `write_bitstream`, writes reports to `reports/`, and copies the bitstream to `spi_pynq_z2_top.bit`.

### Program the Digilent PYNQ-Z2 (JTAG)

```powershell
vivado -mode batch -source scripts/program_pynq_z2.tcl -notrace
```

Or open `spi_pynq_z2_top.bit` in Vivado **Hardware Manager** with the board boot jumper set to **JTAG**, select `xc7z020_1`, and program the device.
