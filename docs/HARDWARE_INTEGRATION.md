# Hardware Integration Guide: Digilent PYNQ-Z2 Target

## 1. PYNQ-Z2 Board Architecture

The physical hardware target for this project is the **Digilent / TUL PYNQ-Z2** development board, built around the **AMD/Xilinx Zynq-7020 SoC** (`xc7z020clg400-1`, speed grade `-1`, CLG400 package).

- **PL Reference Clock:** `125.000 MHz` single-ended clock on pin `H16` (Bank 35), supplied by the onboard **Realtek RTL8211E-VL Gigabit Ethernet PHY** (`U5`, pin 46, `CLK125`). `PHYRSTB` must be deasserted (held high) for `CLK125` to toggle.
- **User I/O (Bank 35, `VCCO = 3.3V`):** Pushbuttons `BTN0` (`D19`), `BTN1` (`D20`), slide switches `SW0` (`M20`), `SW1` (`M19`), and LEDs `LD2` (`N16`), `LD3` (`M14`).
- **Pmod B & Low-Index LEDs (Bank 34, `VCCO = 3.3V`):** Pmod B header (`JB`) pins and LEDs `LD0` (`R14`), `LD1` (`P14`).
- **Standalone PL Design:** No `PS7` Processing System block, MMCM, or Clocking Wizard IP is instantiated in the current baseline (`spi_pynq_z2_top.sv`), which produces Vivado DRC warning `ZPS7-1`.

```text
+-----------------------------------------------------------------------------------+
|                               DIGILENT PYNQ-Z2 BOARD                              |
|                                                                                   |
|   +--------------------------+    +-------------------------------------------+   |
|   | Realtek RTL8211E-VL PHY  |    | AMD Zynq-7020 SoC (xc7z020clg400-1)       |   |
|   | U5 pin 46 -> H16 (125M)  |--> |                                           |   |
|   +--------------------------+    |   +-----------------------------------+   |   |
|                                   |   | Board Top (spi_pynq_z2_top.sv)    |   |   |
|   +--------------------------+    |   | - 2-stage input synchronizers     |   |   |
|   | Pushbuttons BTN0, BTN1   |--> |   | - Start debouncer & edge detect   |   |   |
|   | Slide Switches SW[1:0]   |--> |   | - Incrementing TX pattern gen     |   |   |
|   +--------------------------+    |   | - LED pulse stretchers            |   |   |
|                                   |   |                                   |   |   |
|                                   |   |   +---------------------------+   |   |   |
|                                   |   |   | Generic SPI Master Core   |   |   |   |
|                                   |   |   | (spi_master_top.sv)       |   |   |   |
|                                   |   |   | CLOCK_DIVIDER = 15        |   |   |   |
|                                   |   |   +---------------------------+   |   |   |
|                                   |   +-----------------------------------+   |   |
|                                   |         | pad_sclk, pad_mosi,             |   |
|                                   |         | pad_miso*, pad_cs_n[0..3]       |   |
|                                   +---------|---------------------------------+   |
|                                             |                                     |
|                                             v                                     |
|                               +-------------------------------+                   |
|                               | Pmod B Header JB (Bank 34)    |                   |
|                               | Pin 1: W14 (pad_cs_n[0])      |                   |
|                               | Pin 2: Y14 (pad_mosi)         |                   |
|                               | Pin 3: T11 (pad_miso, pullup) |                   |
|                               | Pin 4: T10 (pad_sclk)         |                   |
|                               | Pin 7: V16 (pad_cs_n[1])      |                   |
|                               | Pin 8: W16 (pad_cs_n[2])      |                   |
|                               | Pin 9: V12 (pad_cs_n[3])      |                   |
|                               +-------------------------------+                   |
|                                             :                                     |
|                                             : (Proposed / Not Yet Wired)          |
|                                             v                                     |
|                               +-------------------------------+                   |
|                               | Intended Mini-Project Targets |                   |
|                               | - NFC module (model TBD)      |                   |
|                               | - BMP280 pressure sensor      |                   |
|                               |   (supports SPI and I2C)      |                   |
|                               +-------------------------------+                   |
+-----------------------------------------------------------------------------------+
```

---

## 2. Generic SPI Master Architecture

The reusable SPI master core (`rtl/master/spi_master_top.sv` → `spi_master.sv`) is parameterized and protocol-agnostic:
- **Synchronous single clock domain** (`sysclk` = 125.0 MHz on board demo top).
- **`CLOCK_DIVIDER = 15`** produces $f_{\text{SCLK}} = 125\text{ MHz} / (2 \times 15) = 4.167\text{ MHz}$ — a conservative initial rate under 5 MHz for unshielded Pmod jumper wiring.
- **Mode 0 default** in `spi_pynq_z2_top.sv` (`CPOL = 0`, `CPHA = 0`), **8-bit MSB-first** (`DATA_WIDTH = 8`, `LSB_FIRST = 0`).
- **4 active-low chip-select lines** (`NUM_SLAVES = 4`), decoded from `sw_slave_sel[1:0]`.
- Optional 32-bit telemetry counters (`ENABLE_PERF = 0` in board demo top).

---

## 3. SPI Master-to-Peripheral Connections (Conceptual)

| Master Signal | Direction (from FPGA) | Connected Peripheral Pin | Notes |
| :--- | :---: | :--- | :--- |
| `pad_sclk` | Output | Shared serial clock input (`SCK`/`SCLK`) | Driven only during `S_TRANSFER` |
| `pad_mosi` | Output | Shared master-out / slave-in (`SDI`/`MOSI`) | Registered output; glitch-free |
| `pad_miso` | Input | Shared slave-out / master-in (`SDO`/`MISO`) | Internal `PULLUP` enabled in XDC |
| `pad_cs_n[k]` | Output (Active-Low) | Dedicated chip-select (`CS`/`CSB`/`SS`) | One unique line per SPI slave |
| `GND` | Reference | Common ground | Required for signal integrity |
| `VCC` | Power (3.3V) | Peripheral supply (`VCC`/`VDD`, if 3.3V compatible) | Confirm sensor board regulator rating |

---

## 4. MOSI, MISO, SCLK, and CS Signals

- **`SCLK` (`T10`)**: Idle low in Mode 0, toggles at 4.167 MHz during an active 8-bit transfer.
- **`MOSI` (`Y14`)**: Outputs `tx_data_reg` MSB-first (`0xA5` on reset, incremented on each debounced `BTN1` press).
- **`MISO` (`T11`)**: Input synchronized through a 2-stage flip-flop chain inside `spi_master.sv`. **Important:** Because `rx_data_wire` is currently unconnected to any output/logic in `spi_pynq_z2_top.sv`, Vivado optimizes away the `pad_miso` `IBUF` during synthesis (16 assigned pins in [`reports/impl_io.rpt`](../reports/impl_io.rpt), 15 active bonded IOBs in [`reports/impl_utilization.rpt`](../reports/impl_utilization.rpt)).
- **`CS_n[3:0]` (`W14`, `V16`, `W16`, `V12`)**: Registered active-low 1-hot chip selects. Exactly one line asserts low for the selected slave during a transaction.

---

## 5. Available Pmod B Connections (Verified XDC vs. Unused)

All Pmod B (`JB`) pins reside on **Bank 34 (`LVCMOS33`, 3.3V)** as defined in [`constraints/pynq_z2/pynq_z2_pins.xdc`](../constraints/pynq_z2/pynq_z2_pins.xdc) and reported in [`reports/impl_io.rpt`](../reports/impl_io.rpt):

| Pmod B Pin | Header Label | FPGA Pin | Assigned Port | Status in Current Design | Drive / Slew / Pull |
| :---: | :---: | :---: | :--- | :--- | :--- |
| Pin 1 | `JB1_P` | `W14` | `pad_cs_n[0]` | **Constrained (Routed)** | 8 mA / `SLOW` |
| Pin 2 | `JB1_N` | `Y14` | `pad_mosi` | **Constrained (Routed)** | 8 mA / `SLOW` |
| Pin 3 | `JB2_P` | `T11` | `pad_miso` | **Constrained (Trimmed by synth — unused load)** | Internal `PULLUP` |
| Pin 4 | `JB2_N` | `T10` | `pad_sclk` | **Constrained (Routed)** | 8 mA / `SLOW` |
| Pin 5 | `GND` | — | Ground | Power reference | — |
| Pin 6 | `VCC` | — | 3.3V | Power output | — |
| Pin 7 | `JB3_P` | `V16` | `pad_cs_n[1]` | **Constrained (Routed)** | 8 mA / `SLOW` |
| Pin 8 | `JB3_N` | `W16` | `pad_cs_n[2]` | **Constrained (Routed)** | 8 mA / `SLOW` |
| Pin 9 | `JB4_P` | `V12` | `pad_cs_n[3]` | **Constrained (Routed)** | 8 mA / `SLOW` |
| Pin 10 | `JB4_N` | `W13` | *(Unassigned)* | **Available spare pin** | — |
| Pin 11 | `GND` | — | Ground | Power reference | — |
| Pin 12 | `VCC` | — | 3.3V | Power output | — |

### Other Constrained Board Pins (Verified XDC / Routed Reports)

| Port | FPGA Pin | Bank | Board Resource | Status |
| :--- | :---: | :---: | :--- | :--- |
| `sysclk` | `H16` | 35 | 125 MHz Ethernet PHY `U5` pin 46 (`CLK125`) | Constrained & Routed (8.000 ns) |
| `reset_btn` | `D19` | 35 | Pushbutton `BTN0` | Constrained & Routed |
| `start_btn` | `D20` | 35 | Pushbutton `BTN1` | Constrained & Routed |
| `sw_slave_sel[0]` | `M20` | 35 | Slide Switch `SW0` | Constrained & Routed |
| `sw_slave_sel[1]` | `M19` | 35 | Slide Switch `SW1` | Constrained & Routed |
| `led_busy` | `R14` | 34 | `LD0` | Constrained & Routed (4 mA / `SLOW`) |
| `led_done` | `P14` | 34 | `LD1` | Constrained & Routed (4 mA / `SLOW`) |
| `led_error` | `N16` | 35 | `LD2` | Constrained & Routed (4 mA / `SLOW`) |
| `led_active` | `M14` | 35 | `LD3` | Constrained & Routed (4 mA / `SLOW`) |

---

## 6. Possible NFC Integration (Proposed — Not Yet Implemented)

- **Selected Peripheral Category:** NFC module (**exact module model not yet specified**; do **not** assume MFRC522 or PN532).
- **Interface Dependency:** NFC reader breakout modules vary by chip and board configuration and may expose **SPI**, **I2C**, or **UART** interfaces. The final wiring, reset/IRQ pins, and protocol driver depend on the exact module selected.
- **If the chosen NFC module uses SPI:** It can share `pad_sclk` (`T10`), `pad_mosi` (`Y14`), and `pad_miso` (`T11`) with a dedicated active-low chip-select (e.g., `pad_cs_n[0]` on `W14` — **proposed only**, not yet wired or verified). Any required module reset or interrupt line could use an unassigned spare pin such as Pmod B Pin 10 (`W13`) or another expansion header.
- **Current Status:** **Planned.** No NFC RTL driver, register sequence, or hardware test evidence exists in this repository.

---

## 7. Possible BMP280 Integration (Proposed — Not Yet Implemented)

- **Selected Peripheral:** **Bosch BMP280** barometric pressure and temperature sensor.
- **Supported Interfaces:** The BMP280 supports both **SPI** (3-wire or 4-wire) and **I2C**. The final interface choice for this mini project has **not** yet been locked in.
- **If SPI (4-wire) is selected:** It can share `pad_sclk` (`T10`), `pad_mosi` (`Y14`), and `pad_miso` (`T11`) with a dedicated chip-select line (e.g., `pad_cs_n[1]` on `V16` — **proposed only**, not yet wired or verified).
- **If I2C is selected:** An I2C master/controller would be required instead of (or in addition to) the SPI master core, with open-drain `SDA`/`SCL` lines and pull-up resistors.
- **Current Status:** **Planned.** No BMP280 RTL driver, calibration compensation math, physical wiring diagram, or hardware test evidence exists in this repository.

---

## 8. Hardware Requirements and Voltage Considerations

- **3.3V Logic Only:** Bank 34 (Pmod B) and Bank 35 operate at `VCCO = 3.3V` (`LVCMOS33`). **Never connect 5V logic directly** to Pmod B pins; use level shifters if any external module operates at 5V.
- **Series Protection:** Pmod B traces on PYNQ-Z2 include onboard series protection resistors, which do not replace proper voltage-level compatibility.
- **Power Budget:** Verify the peak current draw of the chosen NFC module (RF transmission peaks can be significant) against the Pmod B 3.3V rail rating before powering it directly from Pmod B Pin 6.
- **Signal Integrity:** Unshielded jumper wires introduce parasitic inductance and capacitance. Keep `SCLK` conservative (the current 4.167 MHz target is below 5 MHz) until clean edges are confirmed with an oscilloscope or logic analyzer.
- **Timing & DRC Warnings in Current Build:**
  - `TIMING-18` (4 unconstrained inputs, 10 unconstrained outputs): See [`reports/impl_check_timing.rpt`](../reports/impl_check_timing.rpt). Do not add arbitrary `set_input_delay`/`set_output_delay` constraints until actual peripheral datasheet timing specs are known.
  - `ZPS7-1` (1 warning): Missing `PS7` block in the standalone PL-only build ([`reports/impl_drc.rpt`](../reports/impl_drc.rpt)). Expected for standalone JTAG testing; add `PS7` if moving to a full Zynq PS+PL design.

---

## 9. Current Implementation Limitations

1. **No Sensor Drivers:** Neither NFC nor BMP280 RTL drivers exist yet.
2. **Unused Receive Path in Demo Top:** `spi_pynq_z2_top.sv` leaves `rx_data_wire` unused, so Vivado trims `pad_miso` (`IBUF`) and the RX datapath in the standalone demo bitstream.
3. **No Runtime Per-Slave Configuration:** `SPI_MODE`, `CLOCK_DIVIDER`, `DATA_WIDTH`, and `LSB_FIRST` are compile-time parameters uniform across all chip selects in `spi_master.sv`.
4. **No Physical Hardware Verification Yet:** Vivado routed implementation reports and a `.bit` file exist, but no bench oscilloscope/logic-analyzer capture or sensor communication test has been recorded.

---

## 10. Remaining Physical Interfacing Work

1. Confirm the **exact NFC module model**, datasheet, voltage levels, and active interface (SPI/I2C/UART).
2. Decide whether the **BMP280** will be interfaced over **SPI** or **I2C**.
3. Design and simulate dedicated driver FSMs (and an I2C controller if BMP280 uses I2C).
4. Wire `rx_data` in the top-level design to observable logic/outputs so `pad_miso` is retained during synthesis.
5. Connect the modules to Pmod B with verified power/ground and voltage compatibility, then validate waveforms with a logic analyzer/oscilloscope.
6. Add datasheet-backed external timing constraints once peripheral timing budgets are finalized.
