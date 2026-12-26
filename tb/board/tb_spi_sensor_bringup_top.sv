`timescale 1ns/1ps
// -----------------------------------------------------------------------------
// tb_spi_sensor_bringup_top.sv
// Self-checking testbench for spi_sensor_bringup_top.sv
//
// Models:
//   1. Behavioral Bosch BMP280 (SPI Mode 0, MSB-first, pad_cs_n[1])
//   2. Behavioral Elechouse PN532 V3 (SPI Mode 0, LSB-first, pad_cs_n[0])
//   3. Wire loopback on pad_cs_n[2]
// -----------------------------------------------------------------------------

module tb_spi_sensor_bringup_top;

  logic       sysclk;
  logic       reset_btn;
  logic       start_btn;
  logic [1:0] sw_slave_sel;
  logic       pad_sclk;
  logic       pad_mosi;
  logic       pad_miso;
  logic [3:0] pad_cs_n;
  logic       led_busy;
  logic       led_done;
  logic       led_error;
  logic       led_active;

  spi_sensor_bringup_top #(
    .CLOCK_DIVIDER   (6),
    .DEBOUNCE_LIMIT  (4),
    .WAIT_CYCLES     (20),
    .PN532_MAX_POLLS (10)
  ) dut (
    .sysclk       (sysclk),
    .reset_btn    (reset_btn),
    .start_btn    (start_btn),
    .sw_slave_sel (sw_slave_sel),
    .pad_sclk     (pad_sclk),
    .pad_mosi     (pad_mosi),
    .pad_miso     (pad_miso),
    .pad_cs_n     (pad_cs_n),
    .led_busy     (led_busy),
    .led_done     (led_done),
    .led_error    (led_error),
    .led_active   (led_active)
  );

  // 125 MHz clock (8 ns period)
  initial sysclk = 1'b0;
  always #4 sysclk = ~sysclk;

  // Testbench control flags
  logic force_bad_bmp = 1'b0;

  // ---------------------------------------------------------------------------
  // Behavioral BMP280 Slave (Mode 0, MSB-first, active when pad_cs_n[1] == 0)
  // ---------------------------------------------------------------------------
  logic       bmp_miso;
  logic [7:0] bmp_rx_shift;
  int         bmp_bit_cnt;
  int         bmp_byte_cnt;
  logic [7:0] bmp_tx_byte;

  always @(negedge pad_cs_n[1]) begin
    bmp_rx_shift = 8'h00;
    bmp_bit_cnt  = 0;
    bmp_byte_cnt = 0;
    bmp_tx_byte  = 8'h00;
    bmp_miso     = 1'b0;
  end

  always @(posedge pad_sclk) begin
    if (!pad_cs_n[1]) begin
      bmp_rx_shift = {bmp_rx_shift[6:0], pad_mosi};
      bmp_bit_cnt  = bmp_bit_cnt + 1;
      if (bmp_bit_cnt == 8) begin
        bmp_bit_cnt = 0;
        if (bmp_byte_cnt == 0) begin
          if (bmp_rx_shift == 8'hD0) begin
            bmp_tx_byte = force_bad_bmp ? 8'hFF : 8'h58;
          end else begin
            bmp_tx_byte = 8'h00;
          end
          bmp_miso = bmp_tx_byte[7]; // preload bit 7 before Mode 0 rising edge
        end
        bmp_byte_cnt = bmp_byte_cnt + 1;
      end
    end
  end

  always @(negedge pad_sclk) begin
    if (!pad_cs_n[1]) begin
      bmp_miso = bmp_tx_byte[7 - bmp_bit_cnt];
    end
  end

  // ---------------------------------------------------------------------------
  // Behavioral PN532 V3 Slave (Mode 0, LSB-first, active when pad_cs_n[0] == 0)
  // ---------------------------------------------------------------------------
  logic       nfc_miso;
  logic [7:0] nfc_rx_shift;
  int         nfc_bit_cnt;
  int         nfc_byte_cnt;
  logic [7:0] nfc_cmd;
  logic [7:0] nfc_tx_byte;
  int         nfc_stage; // 0=idle/expect cmd, 1=ready for ACK read, 2=ready for RSP read

  function automatic logic [7:0] pn532_ack(input int i);
    case (i)
      1: return 8'h00;
      2: return 8'h00;
      3: return 8'hFF;
      4: return 8'h00;
      5: return 8'hFF;
      6: return 8'h00;
      default: return 8'h00;
    endcase
  endfunction

  function automatic logic [7:0] pn532_rsp(input int i);
    case (i)
      1:  return 8'h00;
      2:  return 8'h00;
      3:  return 8'hFF;
      4:  return 8'h06;
      5:  return 8'hFA;
      6:  return 8'hD5;
      7:  return 8'h03;
      8:  return 8'h32;
      9:  return 8'h01;
      10: return 8'h06;
      11: return 8'h07;
      12: return 8'hE8;
      default: return 8'h00;
    endcase
  endfunction

  always @(negedge pad_cs_n[0]) begin
    nfc_rx_shift = 8'h00;
    nfc_bit_cnt  = 0;
    nfc_byte_cnt = 0;
    nfc_cmd      = 8'h00;
    nfc_tx_byte  = 8'h00;
    nfc_miso     = 1'b0;
  end

  always @(posedge pad_sclk) begin
    if (!pad_cs_n[0]) begin
      // LSB-first capture
      nfc_rx_shift = {pad_mosi, nfc_rx_shift[7:1]};
      nfc_bit_cnt  = nfc_bit_cnt + 1;
      if (nfc_bit_cnt == 8) begin
        nfc_bit_cnt = 0;
        if (nfc_byte_cnt == 0) begin
          nfc_cmd = nfc_rx_shift;
          if (nfc_cmd == 8'h02) begin
            // STATREAD: ready bit = 1
            nfc_tx_byte = (nfc_stage != 0) ? 8'h01 : 8'h00;
          end else if (nfc_cmd == 8'h03) begin
            if (nfc_stage == 1) begin
              nfc_tx_byte = pn532_ack(1);
            end else if (nfc_stage == 2) begin
              nfc_tx_byte = pn532_rsp(1);
            end else begin
              nfc_tx_byte = 8'h00;
            end
          end else if (nfc_cmd == 8'h01) begin
            nfc_stage = 1; // command written -> next ready is ACK
          end
          nfc_miso = nfc_tx_byte[0]; // preload bit 0 before Mode 0 rising edge
        end else if (nfc_cmd == 8'h03) begin
          if (nfc_stage == 1) begin
            nfc_tx_byte = pn532_ack(nfc_byte_cnt + 1);
            if (nfc_byte_cnt == 6) nfc_stage = 2;
          end else if (nfc_stage == 2) begin
            nfc_tx_byte = pn532_rsp(nfc_byte_cnt + 1);
          end
          nfc_miso = nfc_tx_byte[0]; // preload bit 0 before Mode 0 rising edge
        end
        nfc_byte_cnt = nfc_byte_cnt + 1;
      end
    end
  end

  always @(negedge pad_sclk) begin
    if (!pad_cs_n[0]) begin
      // LSB-first drive
      nfc_miso = nfc_tx_byte[nfc_bit_cnt];
    end
  end

  // Shared MISO mux representing physical wired slaves + loopback
  always_comb begin
    if (!pad_cs_n[0])      pad_miso = nfc_miso;
    else if (!pad_cs_n[1]) pad_miso = bmp_miso;
    else if (!pad_cs_n[2]) pad_miso = pad_mosi;
    else                   pad_miso = 1'b1; // pull-up
  end

  // ---------------------------------------------------------------------------
  // Test Utilities
  // ---------------------------------------------------------------------------
  int pass_cnt = 0;
  int fail_cnt = 0;

  task automatic check(input string name, input logic cond);
    if (cond) begin
      pass_cnt = pass_cnt + 1;
      $display("[PASS] %s", name);
    end else begin
      fail_cnt = fail_cnt + 1;
      $display("[FAIL] %s", name);
    end
  endtask

  task automatic apply_reset();
    reset_btn = 1'b1;
    start_btn = 1'b0;
    repeat (6) @(posedge sysclk);
    reset_btn = 1'b0;
    repeat (6) @(posedge sysclk);
  endtask

  task automatic press_start();
    start_btn = 1'b1;
    repeat (12) @(posedge sysclk);
    start_btn = 1'b0;
    repeat (4) @(posedge sysclk);
  endtask

  task automatic wait_idle(input int max_cycles);
    int c;
    c = 0;
    while (led_busy && c < max_cycles) begin
      @(posedge sysclk);
      c = c + 1;
    end
    repeat (4) @(posedge sysclk);
  endtask

  // ---------------------------------------------------------------------------
  // Test Sequence
  // ---------------------------------------------------------------------------
  initial begin
    force_bad_bmp = 1'b0;
    nfc_stage     = 0;
    sw_slave_sel  = 2'b00;
    apply_reset();

    check("Reset: CS all high", pad_cs_n == 4'b1111);
    check("Reset: LEDs all low", {led_busy, led_done, led_error, led_active} == 4'b0000);

    // Test 1: BMP280 CHIP_ID Check (SW=00)
    sw_slave_sel = 2'b00;
    press_start();
    wait_idle(5000);
    check("BMP280: not busy after finish", !led_busy);
    check("BMP280: PASS LED (LD1) high", led_done == 1'b1);
    check("BMP280: ERROR LED (LD2) low", led_error == 1'b0);

    // Test 2: PN532 V3 GetFirmwareVersion Check (SW=01)
    apply_reset();
    nfc_stage    = 0;
    sw_slave_sel = 2'b01;
    press_start();
    wait_idle(20000);
    check("PN532: not busy after finish", !led_busy);
    check("PN532: PASS LED (LD3) high", led_active == 1'b1);
    check("PN532: ERROR LED (LD2) low", led_error == 1'b0);

    // Test 3: Loopback Check (SW=10)
    apply_reset();
    sw_slave_sel = 2'b10;
    press_start();
    wait_idle(5000);
    check("Loopback: PASS LED (LD3) high", led_active == 1'b1);
    check("Loopback: ERROR LED (LD2) low", led_error == 1'b0);

    // Test 4: Run Both BMP280 + PN532 (SW=11)
    apply_reset();
    nfc_stage    = 0;
    sw_slave_sel = 2'b11;
    press_start();
    wait_idle(25000);
    check("Both: BMP280 PASS (LD1) high", led_done == 1'b1);
    check("Both: PN532 PASS (LD3) high", led_active == 1'b1);
    check("Both: ERROR LED (LD2) low", led_error == 1'b0);

    // Test 5: BMP280 Mismatch sets ERROR LED (LD2)
    apply_reset();
    force_bad_bmp = 1'b1;
    sw_slave_sel  = 2'b00;
    press_start();
    wait_idle(5000);
    check("Bad BMP280: PASS LED (LD1) low", led_done == 1'b0);
    check("Bad BMP280: ERROR LED (LD2) high", led_error == 1'b1);

    $display("============================================================");
    $display("BRINGUP TB SUMMARY: %0d passed, %0d failed", pass_cnt, fail_cnt);
    $display("============================================================");
    if (fail_cnt != 0) $fatal(1, "Bring-up testbench failed!");
    $finish;
  end

endmodule
