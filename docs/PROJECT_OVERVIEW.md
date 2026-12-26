# Project Overview

## 1. Project Background

The Serial Peripheral Interface (SPI) is a synchronous, full-duplex, four-wire serial communication protocol widely used in digital and embedded systems for short-distance chip-to-chip data exchange. It connects FPGAs and microcontrollers to peripherals such as sensors, memory devices, converters, and RF/NFC reader modules.

Unlike formally standardized buses such as I2C or PCIe, SPI allows variations in clock polarity (`CPOL`), clock phase (`CPHA`), bit ordering (MSB-first vs. LSB-first), word width, and clock frequency. Hardcoded or vendor-locked SPI controllers often obscure internal protocol behavior and restrict reuse across different target devices.

This mini project delivers a **Parameterized Synthesizable SystemVerilog SPI IP Core** targeting the **Digilent PYNQ-Z2** (AMD/Xilinx Zynq-7020, `xc7z020clg400-1`), built and analyzed in **AMD Vivado 2025.2**.

---

## 2. Motivation

1. **Avoid Vendor IP Lock-in:** Lightweight, native SystemVerilog RTL avoids heavy AXI wrappers when a standalone synchronous controller is sufficient.
2. **Configurability Across Modes & Widths:** Compile-time parameterization enables SPI Modes 0–3, arbitrary word widths ($W \ge 1$), configurable clock division, and multi-slave selection without rewriting core logic.
3. **Clock-Domain Safety:** Using a single synchronous clock domain and flip-flop synchronizers avoids derived/gated `SCLK` trees and metastability hazards.
4. **Clear Path to Sensor Integration:** Provides a verified serial foundation for the mini project's intended peripherals: an **NFC module** and a **BMP280 pressure sensor**.

---

## 3. Problem Statement

Basic SPI implementations frequently exhibit rigid 8-bit Mode 0 limits, unsafe derived clocks, unverified reset/error edge cases, and poor separation between reusable IP logic and board-specific wrappers. The engineering goal is to design, verify in simulation, and implement on the PYNQ-Z2 FPGA a clean, reusable, parameterized SPI IP core that can later support the intended **NFC module** and **BMP280 pressure sensor** integration.

---

## 4. Project Objectives

1. **Synthesizable Core RTL:** Modular SystemVerilog SPI Master and Slave cores supporting Modes 0–3, parameterized `DATA_WIDTH`, `CLOCK_DIVIDER`, `LSB_FIRST`, `NUM_SLAVES`, and optional performance counters.
2. **Verification Suite:** Self-checking unit testbenches, 16-suite integration testbench, and PYNQ-Z2 board-top testbench automated via Python and GitHub Actions CI.
3. **FPGA Implementation on PYNQ-Z2:** Synthesize, place, route, and document timing/utilization/DRC results for `spi_pynq_z2_top` on `xc7z020clg400-1` using AMD Vivado 2025.2.
4. **Hardware Readiness for Intended Peripherals:** Document Pmod B pin mapping, voltage considerations, and remaining work required to interface the intended **NFC module** and **BMP280 pressure sensor**.

---

## 5. Project Scope & Boundary Definition

### In Scope (Implemented / Verified in Repo)
- Synthesizable SystemVerilog RTL for SPI Master, Slave, Clock Generator, Bit Counter, Shift Registers, Chip-Select Controller, and optional Performance Counters.
- Loopback wrapper (`spi_pad_wrapper.sv`) and PYNQ-Z2 demonstration top (`spi_pynq_z2_top.sv`).
- Unit, integration, and board-top SystemVerilog testbenches passing in GitHub Actions CI.
- PYNQ-Z2 XDC constraints, Vivado 2025.2 synthesis/implementation reports (`reports/`), and committed bitstream artifact (`spi_pynq_z2_top.bit`).

### Intended / Planned Extensions (Not Yet Implemented)
- **NFC Module Driver & Physical Integration:** Exact NFC module model is not yet finalized (do not assume MFRC522 or PN532). Required interface depends on the selected module.
- **BMP280 Pressure Sensor Driver & Physical Integration:** BMP280 supports both SPI and I2C. Final interface selection, driver FSM, and compensation logic are pending.
- **Physical Hardware Bench Testing:** Oscilloscope/logic-analyzer captures and live sensor communication on PYNQ-Z2 remain pending.
- **Autonomous Multi-Device Transaction Scheduler:** Architectural specification only (`rtl/scheduler/README.md`).
- **Zynq PS7 / AXI4-Lite Integration:** Optional future enhancement to resolve standalone PL warning `ZPS7-1` and enable software control.

---

## 6. Target Applications (Intended Mini-Project Peripherals)

- **NFC Module Interface:** Future integration once the exact module model and electrical interface (SPI/I2C/UART) are finalized.
- **BMP280 Pressure Sensor:** Future barometric pressure and temperature sensing (supports SPI and I2C; final interface choice pending).
- **General-Purpose FPGA Serial I/O:** Reusable baseline for any SPI-compatible ADC, DAC, display, or sensor peripheral operating at 3.3V logic levels.

---

## 7. Expected Engineering Outcome

This repository delivers a verified, reusable SystemVerilog SPI IP core with routed Vivado 2025.2 implementation evidence on the Digilent PYNQ-Z2 (`xc7z020clg400-1`), paired with transparent, consistent technical documentation covering its current status, warnings, limitations, and next steps toward NFC and BMP280 integration.
