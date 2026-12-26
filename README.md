# SPI_IP — Digilent PYNQ-Z2 (`xc7z020clg400-1`) Setup & Fixes

## Summary

This project implements a parameterized SPI Master/Slave IP core with a dedicated Digilent **PYNQ-Z2** hardware demonstration wrapper (`spi_pynq_z2_top`).

All project configuration issues, wrong FPGA part selection, wrong top-level selection (274-port issue), stale incremental checkpoint reuse, and conflicting XDC constraints have been fixed. An untouched backup of the original project is stored in [`backup_original/`](backup_original/).

> **Environment Blocker (Why Bitstream Was Not Generated Here):**
> The local Vivado 2025.2 installation (`C:\AMDDesignTools\2025.2\Vivado`) does **not** have the **Zynq-7000 (`zynq`)** device family installed. Only `artix7`, `spartan3/6/uplus`, `versal`, and `virtex4/5/6/7` are present in `C:\AMDDesignTools\2025.2\Vivado\data\parts\xilinx`.
> Attempting to target `xc7z020clg400-1` returns:
> `ERROR: [Common 17-69] Command failed: Part 'xc7z020clg400-1' not found`.
> Once Zynq-7000 device support is added via the AMD/Xilinx Installer, run [`scripts/fix_and_build_pynq_z2.tcl`](scripts/fix_and_build_pynq_z2.tcl) to complete synthesis, implementation, reports, and bitstream generation.

---

## Original Problems & Root Causes

| Error | Location | Root Cause | Fix |
| :--- | :--- | :--- | :--- |
| **A**: `[Common 17-55] 'set_property' expects at least one object` | `pynq_z2_pins.xdc` (lines 41–42, 49–62, 85–94, 100–113, 125–132) | Wrong top-level module (`spi_pad_wrapper`) was active instead of `spi_pynq_z2_top`, so ports `sysclk`, `reset_btn`, `start_btn`, `sw_slave_sel[*]`, `pad_cs_n[1..3]`, and `led_*` did not exist. | Set `TopModule = spi_pynq_z2_top` (`TopAutoSet = FALSE`), enabled `spi_pynq_z2_top.sv`. |
| **B**: `[Vivado 12-4739] create_clock: No valid object(s) found for -objects [get_ports sysclk]` | `pynq_z2_pins.xdc` line 43 | `spi_pad_wrapper` uses clock port `clk`; `sysclk` only exists on `spi_pynq_z2_top`. Also, `pynq_z2_timing.xdc` (OOC constraint for `clk`) was active simultaneously. | Switched top to `spi_pynq_z2_top` and disabled `pynq_z2_timing.xdc` (`UserDisabled = 1`). |
| **C**: `[Common 17-69] 'Y14' is not a valid site or package pin name` | `pynq_z2_pins.xdc` line 72 (also `T11` line 76, `T10` line 81) | `SPI_IP.xpr` targeted **Artix-7 `xc7a35tcpg236-1`** (CPG236 package) instead of **Zynq-7000 `xc7z020clg400-1`** (CLG400 package). `Y14`, `T11`, `T10` do not exist in CPG236. | Changed `Part` to `xc7z020clg400-1` across project, `synth_1`, and `impl_1`. |
| **D & E**: `[Place 30-415]` / Overutilization — **274 I/O ports vs. 105 available** | `SPI_IP.xpr` top = `spi_pad_wrapper` | `spi_pad_wrapper` is an internal/verification wrapper exposing **274 ports** (224 bits just for seven 32-bit `perf_*` counters). It cannot fit on `xc7a35tcpg236-1` (106 I/O) or even on `xc7z020clg400-1` (125 PL I/O). | Selected `spi_pynq_z2_top`, reducing external I/O from **274 → 15 ports**. |
| **F**: `[Place 30-68] Instance busy_OBUF_inst (OBUF) is not placed` | `impl_1` place_design | Direct cascade of I/O overutilization on `spi_pad_wrapper`. | Resolved by switching top to `spi_pynq_z2_top` (15 ports). |
| **G**: `[Place 30-99] Placer failed with error: IO Clock Placer failed` | `impl_1` place_design | Direct cascade of unplaced clock/IO buffers (`clk_IBUF_BUFG_inst`, `clk_slave_IBUF_BUFG_inst`, etc.). | Resolved by switching top to `spi_pynq_z2_top` and part to `xc7z020clg400-1`. |

Also cleared the stale Artix-7 incremental checkpoint reference (`SPI_IP.srcs/utils_1/imports/synth_1/spi_pad_wrapper.dcp`) from `synth_1` so Vivado does not reuse data from the wrong part/top.

---

## Dependency Map & I/O Reduction

```text
spi_pynq_z2_top  (15 physical board I/O ports, 125 MHz sysclk)
 └── u_spi_master : spi_master_top (ENABLE_PERF=0, NUM_SLAVES=4, DATA_WIDTH=8, CLOCK_DIVIDER=15, SPI_MODE=0)
      ├── u_master : spi_master
      │    ├── u_fsm    : spi_master_fsm
      │    ├── u_clkgen : spi_clock_gen
      │    ├── u_bitcnt : spi_bit_counter
      │    ├── u_tx     : spi_tx_shift
      │    ├── u_rx     : spi_rx_shift
      │    └── u_cs     : spi_cs_ctrl
      └── u_perf   : spi_perf_counters (disabled; ENABLE=0 generates no logic)
```

| Metric | Before (`spi_pad_wrapper`) | After (`spi_pynq_z2_top`) |
| :--- | :---: | :---: |
| Target Part | `xc7a35tcpg236-1` (Artix-7) | `xc7z020clg400-1` (Zynq-7000) |
| External I/O Ports | **274** | **15** |
| Active XDC Constraints | `pynq_z2_pins.xdc` + `pynq_z2_timing.xdc` | `pynq_z2_pins.xdc` only (`pynq_z2_timing.xdc` disabled for OOC use) |

---

## Files Modified

- [`SPI_IP.xpr`](SPI_IP.xpr): Set part to `xc7z020clg400-1`, enabled `spi_pynq_z2_top.sv`, set top to `spi_pynq_z2_top` (`TopAutoSet = FALSE`), disabled `pynq_z2_timing.xdc`, disabled stale incremental checkpoint on `synth_1`, enabled `tb_spi_pynq_z2_top.sv` as simulation top (`TopAutoSet = FALSE`).
- [`scripts/fix_and_build_pynq_z2.tcl`](scripts/fix_and_build_pynq_z2.tcl): Reproducible Vivado 2025.2 Tcl script to configure, synthesize, implement, generate reports, and copy `spi_pynq_z2_top.bit`.
- `backup_original/`: Untouched backup of original `SPI_IP.xpr` and `SPI_IP.srcs/`.

No RTL files required modification; all SPI modules and `pynq_z2_pins.xdc` were already clean and matched the official Digilent/TUL PYNQ-Z2 master XDC.

---

## Verified PYNQ-Z2 Pin Mapping (`pynq_z2_pins.xdc`)

All Bank 34 and Bank 35 pins use `LVCMOS33`:

| Signal | Direction | Package Pin | Board Resource | Bank |
| :--- | :---: | :---: | :--- | :---: |
| `sysclk` | Input | `H16` | 125 MHz PL Reference Clock (8.000 ns period) | 35 |
| `reset_btn` | Input | `D19` | Pushbutton `BTN0` (active-high sync reset) | 35 |
| `start_btn` | Input | `D20` | Pushbutton `BTN1` (debounced trigger) | 35 |
| `sw_slave_sel[0]` | Input | `M20` | Slide Switch `SW0` | 35 |
| `sw_slave_sel[1]` | Input | `M19` | Slide Switch `SW1` | 35 |
| `pad_cs_n[0]` | Output | `W14` | Pmod B Pin 1 (`JB1_P`) | 34 |
| `pad_mosi` | Output | `Y14` | Pmod B Pin 2 (`JB1_N`) | 34 |
| `pad_miso` | Input | `T11` | Pmod B Pin 3 (`JB2_P`, internal `PULLUP`) | 34 |
| `pad_sclk` | Output | `T10` | Pmod B Pin 4 (`JB2_N`) | 34 |
| `pad_cs_n[1]` | Output | `V16` | Pmod B Pin 7 (`JB3_P`) | 34 |
| `pad_cs_n[2]` | Output | `W16` | Pmod B Pin 8 (`JB3_N`) | 34 |
| `pad_cs_n[3]` | Output | `V12` | Pmod B Pin 9 (`JB4_P`) | 34 |
| `led_busy` | Output | `R14` | `LD0` (Core Busy) | 34 |
| `led_done` | Output | `P14` | `LD1` (Transfer Done, stretched ~100 ms) | 34 |
| `led_error` | Output | `N16` | `LD2` (Error, stretched ~250 ms) | 35 |
| `led_active` | Output | `M14` | `LD3` (Transfer Active) | 35 |

---

## SPI Interface Details

- **Role:** SPI Master (`spi_pynq_z2_top`)
- **Mode:** Mode 0 (`CPOL = 0`, `CPHA = 0`) — sample MISO on rising edge, shift MOSI on falling edge
- **Clock:** `sysclk = 125.000 MHz`, `CLOCK_DIVIDER = 15` → `SCLK = 125 MHz / (2 × 15) = 4.167 MHz`
- **Data Width:** 8 bits, MSB-first (`LSB_FIRST = 0`)
- **Chip Selects:** 4 active-low decoded lines (`pad_cs_n[3:0]`), selected via `SW[1:0]`
- **Payload:** Resets to `0xA5` and increments by 1 on each debounced `BTN1` press (first transfer = `0xA6`).

---

## Simulation Verification (Executed in Vivado 2025.2 XSim)

- **`tb_spi_pynq_z2_top`** (board top): **41 / 41 tests PASSED** (`reports/sim_xsim/`)
  - Reset startup/release, debounce glitch rejection, single-trigger on held button, `SW[1:0]` → `pad_cs_n[3:0]` decode, MOSI payload progression (`0xAC`, `0xAD`), LED stretch timing, CS/SCLK idle states.
- **`spi_tb`** (full SPI core + slave loopback): **74 / 74 tests PASSED** (`reports/sim_spi_tb/`)
  - Modes 0/1/2/3 full-duplex, performance counters, `error`/`select_error`, back-to-back streaming, 1-bit/16-bit/32-bit widths, LSB-first, multi-slave CS, mid-transaction reset, minimum divider boundary.

---

## How to Build the Bitstream (After Installing Zynq-7000 Support)

1. Open **Vivado 2025.2** → **Help → Add Design Tools or Devices...**
2. Check **SoCs → Zynq-7000** and complete installation.
3. Run the automated build script:
   ```powershell
   & "C:\AMDDesignTools\2025.2\Vivado\bin\vivado.bat" -mode batch -source "c:\Users\yasir\Desktop\Verilog\Mini Project\SPI_IP\scripts\fix_and_build_pynq_z2.tcl" -notrace
   ```
   Or open `SPI_IP.xpr` in Vivado GUI and click **Generate Bitstream**.
4. Reports will be written to `reports/`:
   - `synth_utilization.rpt`, `synth_timing_summary.rpt`
   - `impl_io.rpt`, `impl_clocks.rpt`, `impl_timing_summary.rpt`, `impl_utilization.rpt`, `impl_drc.rpt`, `impl_check_timing.rpt`
5. The bitstream will be copied to `spi_pynq_z2_top.bit`.

## Programming & Testing on PYNQ-Z2

1. Connect the PYNQ-Z2 via micro-USB (PROG/JTAG) and set boot jumper to **JTAG**.
2. In Vivado **Hardware Manager**, open target, select `xc7z020_1`, and program `spi_pynq_z2_top.bit`.
3. Select slave `0..3` using switches `SW1:SW0`, press `BTN0` to reset, then press `BTN1` to trigger an SPI frame.
4. Observe `LD1` (Done pulse) and probe **Pmod B** pins 1 (`CS0`), 2 (`MOSI`), 3 (`MISO`), and 4 (`SCLK`) with a logic analyzer or oscilloscope (expect 4.167 MHz SCLK bursts, 8 bits per frame, Mode 0).
