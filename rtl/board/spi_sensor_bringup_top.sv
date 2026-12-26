`timescale 1ns/1ps
// -----------------------------------------------------------------------------
// spi_sensor_bringup_top.sv
// Hardware Bring-Up Wrapper for Digilent PYNQ-Z2 (xc7z020clg400-1)
//
// Connects the unmodified, verified 'spi_master_top' IP core to:
//   1. Bosch BMP280 Pressure Sensor  (4-wire SPI, Mode 0, MSB-first, pad_cs_n[1])
//      - Reads CHIP_ID register 0xD0 (expects 0x58).
//   2. Elechouse NFC Module V3 PN532 (4-wire SPI, Mode 0, LSB-first, pad_cs_n[0])
//      - DIP switch on Elechouse V3 MUST be set to SPI (1=0, 2=1).
//      - Performs bit-reversal around the MSB-first core to match PN532 LSB-first.
//      - Sends GetFirmwareVersion (0x02), polls STATREAD (0x02), verifies ACK
//        (00 00 FF 00 FF 00), polls STATREAD, verifies response header
//        (00 00 FF ... D5 03 32).
//   3. Optional Loopback Test        (pad_cs_n[2], jumper pad_mosi -> pad_miso)
//      - Sends 0xA5 and checks received byte == 0xA5.
//
// Switch Select (SW[1:0]) before pressing BTN1 (start_btn):
//   2'b00 : BMP280 CHIP_ID check
//   2'b01 : PN532 GetFirmwareVersion check
//   2'b10 : SPI Loopback check (0xA5)
//   2'b11 : Run BMP280 check followed by PN532 check
//
// Status LEDs:
//   led_busy   (LD0, R14) : HIGH while a transaction/check is running
//   led_done   (LD1, P14) : HIGH when BMP280 CHIP_ID (0x58) check PASSED
//   led_error  (LD2, N16) : HIGH on timeout, bad ACK, or ID mismatch
//   led_active (LD3, M14) : HIGH when PN532 (or Loopback in SW=10) PASSED
//
// Note: Because rx_data IS consumed by the verification FSM, Vivado retains
//       pad_miso (IBUF) and the full RX shift register path.
// -----------------------------------------------------------------------------

module spi_sensor_bringup_top
  import spi_pkg::*;
#(
  parameter int CLOCK_DIVIDER   = 31,        // 125 MHz / (2*31) = 2.016 MHz SCLK
  parameter int DEBOUNCE_LIMIT  = 1_250_000, // ~10 ms at 125 MHz (override in TB)
  parameter int WAIT_CYCLES     = 125_000,   // ~1 ms at 125 MHz (override in TB)
  parameter int PN532_MAX_POLLS = 100        // up to ~100 ms polling window
)(
  input  logic       sysclk,        // 125 MHz PL clock (H16, Bank 35)
  input  logic       reset_btn,     // BTN0 (D19, Bank 35) active-high reset
  input  logic       start_btn,     // BTN1 (D20, Bank 35) trigger check
  input  logic [1:0] sw_slave_sel,  // SW[1:0] (M20, M19, Bank 35)

  output logic       pad_sclk,      // Pmod B Pin 4 (T10, Bank 34)
  output logic       pad_mosi,      // Pmod B Pin 2 (Y14, Bank 34)
  input  logic       pad_miso,      // Pmod B Pin 3 (T11, Bank 34, PULLUP)
  output logic [3:0] pad_cs_n,      // Pmod B Pins 1, 7, 8, 9 (W14, V16, W16, V12)

  output logic       led_busy,      // LD0 (R14, Bank 34)
  output logic       led_done,      // LD1 (P14, Bank 34) - BMP280 PASS
  output logic       led_error,     // LD2 (N16, Bank 35) - ERROR / FAIL
  output logic       led_active     // LD3 (M14, Bank 35) - PN532 / Loopback PASS
);

  // ---------------------------------------------------------------------------
  // 1. Helper: 8-bit reversal for PN532 LSB-first SPI framing
  // ---------------------------------------------------------------------------
  function automatic logic [7:0] bitrev8(input logic [7:0] b);
    return {b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7]};
  endfunction

  // ---------------------------------------------------------------------------
  // 2. Synchronizers & Debouncer (BTN0, BTN1, SW[1:0])
  // ---------------------------------------------------------------------------
  logic [1:0] rst_sync = 2'b00;
  logic       core_reset;

  always_ff @(posedge sysclk) begin
    rst_sync <= {rst_sync[0], reset_btn};
  end
  assign core_reset = rst_sync[1];

  logic [1:0]  start_sync;
  logic        start_debounced;
  logic        start_debounced_d;
  logic        start_pulse;
  logic [23:0] debounce_cnt;

  always_ff @(posedge sysclk) begin
    if (core_reset) begin
      start_sync        <= 2'b00;
      start_debounced   <= 1'b0;
      start_debounced_d <= 1'b0;
      start_pulse       <= 1'b0;
      debounce_cnt      <= 24'd0;
    end else begin
      start_sync <= {start_sync[0], start_btn};

      if (start_sync[1] != start_debounced) begin
        if (debounce_cnt >= 24'(DEBOUNCE_LIMIT)) begin
          start_debounced <= start_sync[1];
          debounce_cnt    <= 24'd0;
        end else begin
          debounce_cnt <= debounce_cnt + 24'd1;
        end
      end else begin
        debounce_cnt <= 24'd0;
      end

      start_debounced_d <= start_debounced;
      start_pulse       <= start_debounced & ~start_debounced_d;
    end
  end

  logic [1:0] sw_sync_0, sw_sync_1;
  always_ff @(posedge sysclk) begin
    sw_sync_0 <= sw_slave_sel;
    sw_sync_1 <= sw_sync_0;
  end

  // ---------------------------------------------------------------------------
  // 3. Unmodified Parameterized SPI Master Core (8-bit, Mode 0, MSB-first)
  //    External multi-byte pad_cs_n[3:0] is managed directly by the FSM below.
  // ---------------------------------------------------------------------------
  logic       spi_start;
  logic [7:0] spi_tx_data;
  logic [7:0] spi_rx_data;
  logic       spi_busy;
  logic       spi_done;

  spi_master_top #(
    .DATA_WIDTH       (8),
    .CLOCK_DIVIDER    (CLOCK_DIVIDER),
    .SPI_MODE         (0),
    .NUM_SLAVES       (1),
    .MISO_SYNC_STAGES (2),
    .ENABLE_PERF      (1'b0),
    .LSB_FIRST        (1'b0)
  ) u_spi_master (
    .clk                  (sysclk),
    .reset                (core_reset),
    .start                (spi_start),
    .tx_data              (spi_tx_data),
    .slave_select         (1'b0),
    .rx_data              (spi_rx_data),
    .busy                 (spi_busy),
    .done                 (spi_done),
    /* verilator lint_off PINCONNECTEMPTY */
    .error                (),
    .select_error         (),
    .transfer_active      (),
    .sclk                 (pad_sclk),
    .mosi                 (pad_mosi),
    .miso                 (pad_miso),
    .cs_n                 (),
    .perf_clear           (1'b0),
    .perf_txn_count       (),
    .perf_bits_total      (),
    .perf_busy_cycles     (),
    .perf_total_cycles    (),
    .perf_last_latency    (),
    .perf_last_sclk_cycles(),
    .perf_reject_count    ()
    /* verilator lint_on PINCONNECTEMPTY */
  );

  // ---------------------------------------------------------------------------
  // 4. PN532 GetFirmwareVersion Command Frame (10 bytes total including prefix)
  // ---------------------------------------------------------------------------
  function automatic logic [7:0] pn532_cmd_byte(input logic [3:0] idx);
    case (idx)
      4'd0:    return 8'h01; // SPI DATAWRITE prefix
      4'd1:    return 8'h00; // Preamble
      4'd2:    return 8'h00; // Start code 1
      4'd3:    return 8'hFF; // Start code 2
      4'd4:    return 8'h02; // LEN (TFI + CMD)
      4'd5:    return 8'hFE; // LCS (~LEN + 1)
      4'd6:    return 8'hD4; // TFI (Host -> PN532)
      4'd7:    return 8'h02; // CMD (GetFirmwareVersion)
      4'd8:    return 8'h2A; // DCS (~(0xD4 + 0x02) + 1)
      4'd9:    return 8'h00; // Postamble
      default: return 8'h00;
    endcase
  endfunction

  // ---------------------------------------------------------------------------
  // 5. Sensor Bring-Up Sequencer FSM
  // ---------------------------------------------------------------------------
  typedef enum logic [4:0] {
    ST_IDLE,
    ST_BMP_CS_LOW,
    ST_BMP_SEND,
    ST_BMP_WAIT,
    ST_BMP_CS_HIGH,
    ST_LOOP_CS_LOW,
    ST_LOOP_SEND,
    ST_LOOP_WAIT,
    ST_LOOP_CS_HIGH,
    ST_NFC_WAKE_WAIT,
    ST_NFC_CMD_CS_LOW,
    ST_NFC_CMD_SEND,
    ST_NFC_CMD_WAIT,
    ST_NFC_CMD_CS_HIGH,
    ST_NFC_POLL_DELAY,
    ST_NFC_POLL_CS_LOW,
    ST_NFC_POLL_SEND,
    ST_NFC_POLL_WAIT,
    ST_NFC_POLL_CS_HIGH,
    ST_NFC_ACK_CS_LOW,
    ST_NFC_ACK_SEND,
    ST_NFC_ACK_WAIT,
    ST_NFC_ACK_CS_HIGH,
    ST_NFC_RSP_CS_LOW,
    ST_NFC_RSP_SEND,
    ST_NFC_RSP_WAIT,
    ST_NFC_RSP_CS_HIGH
  } state_t;

  state_t      state;
  logic [1:0]  mode_reg;
  logic [3:0]  byte_idx;
  logic [23:0] wait_cnt;
  logic [7:0]  poll_cnt;
  logic        poll_for_rsp; // 0 = polling for ACK, 1 = polling for Response

  logic        bmp_pass_r;
  logic        nfc_pass_r;
  logic        err_r;
  logic        ack_ok_r;
  logic        rsp_ok_r;
  logic [3:0]  cs_n_r;

  logic [7:0]  rx_pn532;
  assign rx_pn532 = bitrev8(spi_rx_data);

  // Use a short guard time for CS setup/hold (~16 sysclk cycles)
  localparam int CS_GUARD = 16;

  always_ff @(posedge sysclk) begin
    if (core_reset) begin
      state        <= ST_IDLE;
      mode_reg     <= 2'b00;
      byte_idx     <= 4'd0;
      wait_cnt     <= 24'd0;
      poll_cnt     <= 8'd0;
      poll_for_rsp <= 1'b0;
      spi_start    <= 1'b0;
      spi_tx_data  <= 8'h00;
      cs_n_r       <= 4'b1111;
      bmp_pass_r   <= 1'b0;
      nfc_pass_r   <= 1'b0;
      err_r        <= 1'b0;
      ack_ok_r     <= 1'b1;
      rsp_ok_r     <= 1'b1;
    end else begin
      spi_start <= 1'b0; // default single-cycle strobe

      case (state)
        ST_IDLE: begin
          cs_n_r <= 4'b1111;
          if (start_pulse) begin
            mode_reg <= sw_sync_1;
            err_r    <= 1'b0;
            byte_idx <= 4'd0;
            wait_cnt <= 24'd0;
            poll_cnt <= 8'd0;
            case (sw_sync_1)
              2'b00: begin // BMP280 only
                bmp_pass_r <= 1'b0;
                state      <= ST_BMP_CS_LOW;
              end
              2'b01: begin // PN532 only
                nfc_pass_r <= 1'b0;
                state      <= ST_NFC_WAKE_WAIT;
              end
              2'b10: begin // Loopback only (0xA5 on pad_cs_n[2])
                nfc_pass_r <= 1'b0;
                state      <= ST_LOOP_CS_LOW;
              end
              default: begin // Run BMP280 then PN532
                bmp_pass_r <= 1'b0;
                nfc_pass_r <= 1'b0;
                state      <= ST_BMP_CS_LOW;
              end
            endcase
          end
        end

        // ---------------------------------------------------------------------
        // BMP280 CHIP_ID Read (pad_cs_n[1], MSB-first, Mode 0)
        // Byte 0: 0xD0 (read register 0x50|0x80)
        // Byte 1: 0x00 (dummy) -> expects 0x58
        // ---------------------------------------------------------------------
        ST_BMP_CS_LOW: begin
          cs_n_r <= 4'b1101; // assert pad_cs_n[1] low
          if (wait_cnt >= 24'(CS_GUARD)) begin
            wait_cnt <= 24'd0;
            byte_idx <= 4'd0;
            state    <= ST_BMP_SEND;
          end else begin
            wait_cnt <= wait_cnt + 24'd1;
          end
        end

        ST_BMP_SEND: begin
          if (!spi_busy) begin
            spi_tx_data <= (byte_idx == 4'd0) ? 8'hD0 : 8'h00;
            spi_start   <= 1'b1;
            state       <= ST_BMP_WAIT;
          end
        end

        ST_BMP_WAIT: begin
          if (spi_done) begin
            if (byte_idx == 4'd0) begin
              byte_idx <= 4'd1;
              state    <= ST_BMP_SEND;
            end else begin
              if (spi_rx_data == 8'h58) begin
                bmp_pass_r <= 1'b1;
              end else begin
                err_r <= 1'b1;
              end
              wait_cnt <= 24'd0;
              state    <= ST_BMP_CS_HIGH;
            end
          end
        end

        ST_BMP_CS_HIGH: begin
          if (wait_cnt >= 24'(CS_GUARD)) begin
            cs_n_r   <= 4'b1111;
            wait_cnt <= 24'd0;
            if (mode_reg == 2'b11) begin
              state <= ST_NFC_WAKE_WAIT;
            end else begin
              state <= ST_IDLE;
            end
          end else begin
            wait_cnt <= wait_cnt + 24'd1;
          end
        end

        // ---------------------------------------------------------------------
        // Simple Loopback Check (pad_cs_n[2], jumper pad_mosi -> pad_miso)
        // ---------------------------------------------------------------------
        ST_LOOP_CS_LOW: begin
          cs_n_r <= 4'b1011; // assert pad_cs_n[2] low
          if (wait_cnt >= 24'(CS_GUARD)) begin
            wait_cnt <= 24'd0;
            state    <= ST_LOOP_SEND;
          end else begin
            wait_cnt <= wait_cnt + 24'd1;
          end
        end

        ST_LOOP_SEND: begin
          if (!spi_busy) begin
            spi_tx_data <= 8'hA5;
            spi_start   <= 1'b1;
            state       <= ST_LOOP_WAIT;
          end
        end

        ST_LOOP_WAIT: begin
          if (spi_done) begin
            if (spi_rx_data == 8'hA5) begin
              nfc_pass_r <= 1'b1;
            end else begin
              err_r <= 1'b1;
            end
            wait_cnt <= 24'd0;
            state    <= ST_LOOP_CS_HIGH;
          end
        end

        ST_LOOP_CS_HIGH: begin
          if (wait_cnt >= 24'(CS_GUARD)) begin
            cs_n_r   <= 4'b1111;
            wait_cnt <= 24'd0;
            state    <= ST_IDLE;
          end else begin
            wait_cnt <= wait_cnt + 24'd1;
          end
        end

        // ---------------------------------------------------------------------
        // Elechouse PN532 V3 GetFirmwareVersion (pad_cs_n[0], LSB-first via bitrev8)
        // ---------------------------------------------------------------------
        ST_NFC_WAKE_WAIT: begin
          cs_n_r <= 4'b1110; // pull SS low to wake PN532
          if (wait_cnt >= 24'(WAIT_CYCLES)) begin
            wait_cnt     <= 24'd0;
            byte_idx     <= 4'd0;
            poll_for_rsp <= 1'b0;
            poll_cnt     <= 8'd0;
            state        <= ST_NFC_CMD_CS_LOW;
          end else begin
            wait_cnt <= wait_cnt + 24'd1;
          end
        end

        ST_NFC_CMD_CS_LOW: begin
          cs_n_r <= 4'b1110;
          if (wait_cnt >= 24'(CS_GUARD)) begin
            wait_cnt <= 24'd0;
            state    <= ST_NFC_CMD_SEND;
          end else begin
            wait_cnt <= wait_cnt + 24'd1;
          end
        end

        ST_NFC_CMD_SEND: begin
          if (!spi_busy) begin
            spi_tx_data <= bitrev8(pn532_cmd_byte(byte_idx));
            spi_start   <= 1'b1;
            state       <= ST_NFC_CMD_WAIT;
          end
        end

        ST_NFC_CMD_WAIT: begin
          if (spi_done) begin
            if (byte_idx == 4'd9) begin
              wait_cnt <= 24'd0;
              state    <= ST_NFC_CMD_CS_HIGH;
            end else begin
              byte_idx <= byte_idx + 4'd1;
              state    <= ST_NFC_CMD_SEND;
            end
          end
        end

        ST_NFC_CMD_CS_HIGH: begin
          if (wait_cnt >= 24'(CS_GUARD)) begin
            cs_n_r   <= 4'b1111;
            wait_cnt <= 24'd0;
            state    <= ST_NFC_POLL_DELAY;
          end else begin
            wait_cnt <= wait_cnt + 24'd1;
          end
        end

        ST_NFC_POLL_DELAY: begin
          cs_n_r <= 4'b1111;
          if (wait_cnt >= 24'(WAIT_CYCLES)) begin
            wait_cnt <= 24'd0;
            state    <= ST_NFC_POLL_CS_LOW;
          end else begin
            wait_cnt <= wait_cnt + 24'd1;
          end
        end

        // STATREAD: send 0x02, then read 1 status byte; bit[0] == 1 means ready
        ST_NFC_POLL_CS_LOW: begin
          cs_n_r <= 4'b1110;
          if (wait_cnt >= 24'(CS_GUARD)) begin
            wait_cnt <= 24'd0;
            byte_idx <= 4'd0;
            state    <= ST_NFC_POLL_SEND;
          end else begin
            wait_cnt <= wait_cnt + 24'd1;
          end
        end

        ST_NFC_POLL_SEND: begin
          if (!spi_busy) begin
            spi_tx_data <= (byte_idx == 4'd0) ? bitrev8(8'h02) : 8'h00;
            spi_start   <= 1'b1;
            state       <= ST_NFC_POLL_WAIT;
          end
        end

        ST_NFC_POLL_WAIT: begin
          if (spi_done) begin
            if (byte_idx == 4'd0) begin
              byte_idx <= 4'd1;
              state    <= ST_NFC_POLL_SEND;
            end else begin
              wait_cnt <= 24'd0;
              state    <= ST_NFC_POLL_CS_HIGH;
              // Save ready flag in ack_ok_r/byte_idx reuse via poll_ready logic below:
              if (rx_pn532[0] == 1'b1) begin
                // Ready! Advance to read ACK or Response
                byte_idx <= 4'd15; // marker: ready
              end else begin
                byte_idx <= 4'd0;  // marker: not ready
              end
            end
          end
        end

        ST_NFC_POLL_CS_HIGH: begin
          if (wait_cnt >= 24'(CS_GUARD)) begin
            cs_n_r   <= 4'b1111;
            wait_cnt <= 24'd0;
            if (byte_idx == 4'd15) begin
              byte_idx <= 4'd0;
              if (!poll_for_rsp) begin
                ack_ok_r <= 1'b1;
                state    <= ST_NFC_ACK_CS_LOW;
              end else begin
                rsp_ok_r <= 1'b1;
                state    <= ST_NFC_RSP_CS_LOW;
              end
            end else if (poll_cnt >= 8'(PN532_MAX_POLLS)) begin
              err_r <= 1'b1;
              state <= ST_IDLE;
            end else begin
              poll_cnt <= poll_cnt + 8'd1;
              state    <= ST_NFC_POLL_DELAY;
            end
          end else begin
            wait_cnt <= wait_cnt + 24'd1;
          end
        end

        // Read ACK Frame: send DATAREAD (0x03), read 6 bytes (00 00 FF 00 FF 00)
        ST_NFC_ACK_CS_LOW: begin
          cs_n_r <= 4'b1110;
          if (wait_cnt >= 24'(CS_GUARD)) begin
            wait_cnt <= 24'd0;
            byte_idx <= 4'd0;
            state    <= ST_NFC_ACK_SEND;
          end else begin
            wait_cnt <= wait_cnt + 24'd1;
          end
        end

        ST_NFC_ACK_SEND: begin
          if (!spi_busy) begin
            spi_tx_data <= (byte_idx == 4'd0) ? bitrev8(8'h03) : 8'h00;
            spi_start   <= 1'b1;
            state       <= ST_NFC_ACK_WAIT;
          end
        end

        ST_NFC_ACK_WAIT: begin
          if (spi_done) begin
            case (byte_idx)
              4'd0: ; // DATAREAD prefix echo ignored
              4'd1: if (rx_pn532 != 8'h00) ack_ok_r <= 1'b0;
              4'd2: if (rx_pn532 != 8'h00) ack_ok_r <= 1'b0;
              4'd3: if (rx_pn532 != 8'hFF) ack_ok_r <= 1'b0;
              4'd4: if (rx_pn532 != 8'h00) ack_ok_r <= 1'b0;
              4'd5: if (rx_pn532 != 8'hFF) ack_ok_r <= 1'b0;
              4'd6: if (rx_pn532 != 8'h00) ack_ok_r <= 1'b0;
              default: ;
            endcase
            if (byte_idx == 4'd6) begin
              wait_cnt <= 24'd0;
              state    <= ST_NFC_ACK_CS_HIGH;
            end else begin
              byte_idx <= byte_idx + 4'd1;
              state    <= ST_NFC_ACK_SEND;
            end
          end
        end

        ST_NFC_ACK_CS_HIGH: begin
          if (wait_cnt >= 24'(CS_GUARD)) begin
            cs_n_r   <= 4'b1111;
            wait_cnt <= 24'd0;
            if (!ack_ok_r) begin
              err_r <= 1'b1;
              state <= ST_IDLE;
            end else begin
              poll_for_rsp <= 1'b1;
              poll_cnt     <= 8'd0;
              state        <= ST_NFC_POLL_DELAY;
            end
          end else begin
            wait_cnt <= wait_cnt + 24'd1;
          end
        end

        // Read GetFirmwareVersion Response: send 0x03, read 12 bytes
        // Expect: [0..2]=00 00 FF, [5]=D5, [6]=03, [7]=32 (PN532 IC)
        ST_NFC_RSP_CS_LOW: begin
          cs_n_r <= 4'b1110;
          if (wait_cnt >= 24'(CS_GUARD)) begin
            wait_cnt <= 24'd0;
            byte_idx <= 4'd0;
            state    <= ST_NFC_RSP_SEND;
          end else begin
            wait_cnt <= wait_cnt + 24'd1;
          end
        end

        ST_NFC_RSP_SEND: begin
          if (!spi_busy) begin
            spi_tx_data <= (byte_idx == 4'd0) ? bitrev8(8'h03) : 8'h00;
            spi_start   <= 1'b1;
            state       <= ST_NFC_RSP_WAIT;
          end
        end

        ST_NFC_RSP_WAIT: begin
          if (spi_done) begin
            case (byte_idx)
              4'd0: ; // DATAREAD prefix echo ignored
              4'd1: if (rx_pn532 != 8'h00) rsp_ok_r <= 1'b0;
              4'd2: if (rx_pn532 != 8'h00) rsp_ok_r <= 1'b0;
              4'd3: if (rx_pn532 != 8'hFF) rsp_ok_r <= 1'b0;
              4'd6: if (rx_pn532 != 8'hD5) rsp_ok_r <= 1'b0; // TFI
              4'd7: if (rx_pn532 != 8'h03) rsp_ok_r <= 1'b0; // CMD+1
              4'd8: if (rx_pn532 != 8'h32) rsp_ok_r <= 1'b0; // IC = PN532
              default: ;
            endcase
            if (byte_idx == 4'd12) begin
              wait_cnt <= 24'd0;
              state    <= ST_NFC_RSP_CS_HIGH;
            end else begin
              byte_idx <= byte_idx + 4'd1;
              state    <= ST_NFC_RSP_SEND;
            end
          end
        end

        ST_NFC_RSP_CS_HIGH: begin
          if (wait_cnt >= 24'(CS_GUARD)) begin
            cs_n_r   <= 4'b1111;
            wait_cnt <= 24'd0;
            if (rsp_ok_r) begin
              nfc_pass_r <= 1'b1;
            end else begin
              err_r <= 1'b1;
            end
            state <= ST_IDLE;
          end else begin
            wait_cnt <= wait_cnt + 24'd1;
          end
        end

        default: state <= ST_IDLE;
      endcase
    end
  end

  assign pad_cs_n   = cs_n_r;
  assign led_busy   = (state != ST_IDLE);
  assign led_done   = bmp_pass_r;
  assign led_error  = err_r;
  assign led_active = nfc_pass_r;

endmodule
