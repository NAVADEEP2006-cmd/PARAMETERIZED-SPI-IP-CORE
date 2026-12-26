# Implementation Status Tracker

This document provides an evidence-based status report for every subsystem, verification layer, and deliverable in the **Parameterized SPI IP Core** project on the **Digilent PYNQ-Z2 (`xc7z020clg400-1`)**.

---

## Status Categories

| Status | Exact Definition |
| :--- | :--- |
| **Planned** | Intended feature, peripheral, or extension; no RTL implementation or hardware integration exists yet. |
| **Implemented** | Synthesizable SystemVerilog RTL or automation script exists in the repository. |
| **Simulation Verified** | Passes automated linting and self-checking simulation suites with documented assertions (GitHub Actions CI). |
| **FPGA Implemented** | Successfully synthesized, placed, routed, and timing-closed in AMD Vivado with reports present in `reports/`. |
| **Hardware Tested** | Programmed onto a physical PYNQ-Z2 board and validated using lab instruments or attached physical peripherals. |

---

## 1. Subsystem Implementation Matrix

| Subsystem / Component | Source Path | Implemented | Simulation Verified | FPGA Implemented | Hardware Tested | Planned / Pending Notes |
| :--- | :--- | :---: | :---: | :---: | :---: | :--- |
| **Shared Package (`spi_pkg`)** | `rtl/common/spi_pkg.sv` | Yes | Yes | Yes | No | Constant helper functions & timing formulas. |
| **SPI Master FSM** | `rtl/master/spi_master_fsm.sv` | Yes | Yes | Yes | No | 5-state Moore engine (`tb_spi_master_fsm.sv` + `spi_tb.sv`). |
| **SCLK Clock Generator** | `rtl/master/spi_clock_gen.sv` | Yes | Yes | Yes | No | Modes 0–3, divider strobes (`tb_spi_clock_gen.sv` + `spi_tb.sv`). |
| **Bit Counter** | `rtl/master/spi_bit_counter.sv` | Yes | Yes | Yes | No | Parameterized widths (`tb_spi_bit_counter.sv`). |
| **TX Shift Register** | `rtl/master/spi_tx_shift.sv` | Yes | Yes | Yes | No | Preload, MSB/LSB-first (`tb_spi_shift_regs.sv`). |
| **RX Shift Register** | `rtl/master/spi_rx_shift.sv` | Yes | Yes | No* | No | \*Optimized away in `spi_pynq_z2_top` build because `rx_data_wire` is unused. |
| **Chip Select Controller** | `rtl/master/spi_cs_ctrl.sv` | Yes | Yes | Yes | No | Registered 1-hot active-low decoder (`tb_spi_cs_ctrl.sv`). |
| **Performance Counters** | `rtl/master/spi_perf_counters.sv` | Yes | Yes | No* | No | \*Disabled (`ENABLE_PERF = 0`) in `spi_pynq_z2_top` build. |
| **Core SPI Master** | `rtl/master/spi_master.sv` | Yes | Yes | Yes | No | Integrated in `spi_master_top` and `spi_pynq_z2_top`. |
| **SPI Master Top** | `rtl/master/spi_master_top.sv` | Yes | Yes | Yes | No | Reusable top-level master wrapper. |
| **SPI Slave Core** | `rtl/slave/spi_slave.sv` | Yes | Yes | No | No | Verified in loopback simulation; not instantiated on board demo top. |
| **Slave Tri-State Top** | `rtl/slave/spi_slave_top.sv` | Yes | Yes | No | No | Tri-state `pad_miso` wrapper verified in simulation. |
| **Pad & Loopback Wrapper** | `rtl/common/spi_pad_wrapper.sv` | Yes | Yes | No | No | 274-port verification wrapper; not intended for direct pin mapping. |
| **PYNQ-Z2 Demo Top** | `rtl/board/spi_pynq_z2_top.sv` | Yes | Yes | Yes | No | 16 user I/O pins (15 active IOBs); routed reports + `.bit` present. |
| **Multi-Device Scheduler** | `rtl/scheduler/README.md` | No | No | No | No | **Planned** specification only; no RTL implemented. |
| **NFC Module Driver & Integration** | *(None yet)* | No | No | No | No | **Planned** — exact module model and interface TBD. |
| **BMP280 Driver & Integration** | *(None yet)* | No | No | No | No | **Planned** — supports SPI & I2C; final interface and driver TBD. |

---

## 2. Simulation Verification Summary

Automated CI workflow [`.github/workflows/spi-ci.yml`](../.github/workflows/spi-ci.yml) passed all jobs on commit `a65ce57` (`main`):
- **Verilator Lint:** Passed (`verilator-lint`)
- **Unit Testbenches (Icarus Verilog):** 5 modular suites passed (`unit-tests`)
- **Integration Testbench (Icarus Verilog):** 16 suites, 57 static `check_result` calls, **74 runtime checks** passed (`integration-iverilog`)
- **Board Demonstration Top Testbench (Icarus Verilog):** 7 test groups, **41 runtime checks** passed (`board-top-iverilog`)
- **Verilator Modern Simulation:** Passed (`simulation-verilator`)

### Integration Testbench Breakdown (`tb/integration/spi_tb.sv`)

| Suite | Verification Scope | Static Calls | Runtime Checks | Status |
| :---: | :--- | :---: | :---: | :---: |
| Test 1 | Power-on Reset & Quiescent States | 7 | 7 | PASS |
| Test 2 | SPI Mode 0 Full-Duplex Loopback | 4 | 4 | PASS |
| Test 3 | SPI Mode 1 Full-Duplex Loopback | 2 | 2 | PASS |
| Test 4 | SPI Mode 2 Full-Duplex Loopback | 2 | 2 | PASS |
| Test 5 | SPI Mode 3 Full-Duplex Loopback | 2 | 2 | PASS |
| Test 6 | Performance & Telemetry Counters | 5 | 5 | PASS |
| Test 7 | Error vs. Select-Error Separation | 5 | 5 | PASS |
| Test 8 | Back-to-Back Streaming (4 iterations) | 1 | 4 | PASS |
| Test 9 | 16-Bit Word Transfer | 2 | 2 | PASS |
| Test 10 | 32-Bit Word Transfer | 2 | 2 | PASS |
| Test 11 | LSB-First Bit Order Transfer | 2 | 2 | PASS |
| Test 12 | Multi-Slave CS Mutual Exclusion ($N=4$) | 3 | 17 | PASS |
| Test 13 | Mid-Transaction Reset Recovery | 5 | 5 | PASS |
| Test 14 | 1-Bit Word Corner Case | 4 | 4 | PASS |
| Test 15 | Minimum Legal Clock Divider Boundary | 3 | 3 | PASS |
| Test 16a/b | Reset-Before / Reset-After Transfer | 8 | 8 | PASS |
| **Total** | **16 Suites** | **57** | **74** | **PASS (CI)** |

### Board-Top Testbench Breakdown (`tb/board/tb_spi_pynq_z2_top.sv`)

| Test Group | Scope | Runtime Checks | Status |
| :---: | :--- | :---: | :---: |
| Test 1 | Reset Startup & Release | 7 | PASS |
| Test 2 | Start-Button Sync & Debouncing | 3 | PASS |
| Test 3 | Single Transaction Per Press | 3 | PASS |
| Test 4 | `SW[1:0]` Slave Selection Decode | 16 | PASS |
| Test 5 | MOSI Payload Progression (`0xAC`, `0xAD`) | 2 | PASS |
| Test 6 | LED Status & Pulse Stretching | 6 | PASS |
| Test 7 | Physical SPI Bus & CS Timing | 4 | PASS |
| **Total** | **7 Groups** | **41** | **PASS (CI)** |

---

## 3. FPGA Implementation Evidence (AMD Vivado 2025.2)

Committed routed implementation artifacts for `spi_pynq_z2_top` on `xc7z020clg400-1`:

- **Bitstream artifact:** [`spi_pynq_z2_top.bit`](../spi_pynq_z2_top.bit) (4,045,691 bytes). *Note: Verify by regenerating from source via `scripts/fix_and_build_pynq_z2.tcl` if RTL or constraints are modified.*
- **Synthesis & Implementation Reports:**
  - [`reports/synth_utilization.rpt`](../reports/synth_utilization.rpt) — 128 Slice LUTs, 126 Slice Registers, 0 Latches, 15 Bonded IOB
  - [`reports/synth_timing_summary.rpt`](../reports/synth_timing_summary.rpt) — WNS +3.291 ns, TNS 0.000 ns, WHS +0.070 ns
  - [`reports/impl_utilization.rpt`](../reports/impl_utilization.rpt) — 128 Slice LUTs (0.24%), 126 Slice Registers (0.12%), 50 Slices (0.38%), 15 Bonded IOB (12.00%), 1 BUFGCTRL
  - [`reports/impl_timing_summary.rpt`](../reports/impl_timing_summary.rpt) — **Routed**: WNS **+3.242 ns**, TNS **0.000 ns**, 0 / 312 failing endpoints; WHS +0.039 ns, THS 0.000 ns; WPWS +3.500 ns. All user-specified timing constraints met.
  - [`reports/impl_clocks.rpt`](../reports/impl_clocks.rpt) — `sysclk` 8.000 ns (125.000 MHz)
  - [`reports/impl_io.rpt`](../reports/impl_io.rpt) — 16 assigned user I/O pins (`LVCMOS33`, Banks 34 & 35)
  - [`reports/impl_check_timing.rpt`](../reports/impl_check_timing.rpt) — 4 inputs missing input delay, 10 outputs missing output delay (`TIMING-18`)
  - [`reports/impl_drc.rpt`](../reports/impl_drc.rpt) — 1 warning: `ZPS7-1` (*PS7 block required*)

---

## 4. Remaining Work Before Hardware Sign-Off

1. **Physical PYNQ-Z2 Testing:** Program `spi_pynq_z2_top.bit` via JTAG and capture `SCLK`, `MOSI`, and `CS_n` waveforms on Pmod B using a logic analyzer or oscilloscope.
2. **NFC Module Integration:** Select the exact NFC module model, verify voltage/interface compatibility, implement driver logic, and test on hardware.
3. **BMP280 Integration:** Select SPI or I2C for the BMP280, implement driver and compensation logic, and test on hardware.
4. **Receive Path Exposure:** Connect `rx_data` in the top-level design so `pad_miso` is not trimmed during synthesis.
5. **Constraint Finalization:** Add justified input/output delay constraints once external peripheral timing budgets are finalized; optionally instantiate `PS7` if migrating to a full Zynq SoC design.
