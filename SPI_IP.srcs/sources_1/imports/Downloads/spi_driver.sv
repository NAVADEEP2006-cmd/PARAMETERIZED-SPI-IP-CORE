`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Engineer: MOHAMMAD YASIR
// Design Name: SPI_DRIVER
// Module Name: spi_driver
// Project Name: Serial Protocol Interface(SPI)
// Description: SPI driver class, transaction definition, and virtual interface.
//              Reads spi_transaction objects from the driver mailbox and drives
//              the DUT interface signals.
//////////////////////////////////////////////////////////////////////////////////

// -----------------------------------------------------------------------------
// SPI Transaction Class
// -----------------------------------------------------------------------------
class spi_transaction #(
    parameter integer DATA_WIDTH  = 8,
    parameter integer SLAVE_COUNT = 1
);
    rand bit [DATA_WIDTH-1:0] master_tx;
    rand bit [DATA_WIDTH-1:0] slave_tx;
    rand int unsigned         slave_sel;

    constraint c_slave_sel {
        slave_sel < SLAVE_COUNT;
    }

    function new();
    endfunction
endclass

// -----------------------------------------------------------------------------
// SPI Verification Interface
// -----------------------------------------------------------------------------
interface spi_interface #(
    parameter integer DATA_WIDTH  = 8,
    parameter integer SLAVE_COUNT = 1
)(
    input logic clk
);
    logic [DATA_WIDTH-1:0]             master_tx_data;
    logic [($clog2(SLAVE_COUNT > 1 ? SLAVE_COUNT : 2))-1:0] slave_select;
    logic [(SLAVE_COUNT*DATA_WIDTH)-1:0] slave_tx_data_flat;
    logic                              start;
    logic                              done;
    logic                              busy;
    logic                              error;
    logic                              select_error;
    logic [DATA_WIDTH-1:0]             master_rx_data;
endinterface

// -----------------------------------------------------------------------------
// SPI Driver Class
// -----------------------------------------------------------------------------
class spi_driver #(
    parameter integer DATA_WIDTH  = 8,
    parameter integer SLAVE_COUNT = 1
);

    virtual spi_interface #(DATA_WIDTH, SLAVE_COUNT) vif;
    mailbox #(spi_transaction #(DATA_WIDTH, SLAVE_COUNT)) drv_mbx;

    function automatic new(input virtual spi_interface #(DATA_WIDTH, SLAVE_COUNT) vif,
                           input mailbox #(spi_transaction #(DATA_WIDTH, SLAVE_COUNT)) drv_mbx);
        this.vif     = vif;
        this.drv_mbx = drv_mbx;
    endfunction

    task automatic run();
        spi_transaction #(DATA_WIDTH, SLAVE_COUNT) tr;
        bit [(SLAVE_COUNT*DATA_WIDTH)-1:0] tx_flat;
        forever begin
            drv_mbx.get(tr);

            // Build the flattened slave-tx vector locally (blocking, on a
            // private variable) so the interface is updated with a single
            // nonblocking write - avoids two overlapping NBA writes to the
            // same vector in one time step.
            tx_flat = '0;
            tx_flat[(tr.slave_sel+1)*DATA_WIDTH-1 -: DATA_WIDTH] = tr.slave_tx;

            // Nonblocking assignments here are required: this task and the
            // DUT's always @(posedge clk) blocks are both sensitive to the
            // same clock edge. Using blocking '=' would race with the DUT's
            // sampling of 'start' on this same edge (result is simulator-
            // dependent). '<=' guarantees the DUT samples the OLD value on
            // this edge and the NEW value from the following edge onward.
            @(posedge vif.clk);
            vif.master_tx_data     <= tr.master_tx;
            vif.slave_select       <= tr.slave_sel;
            vif.slave_tx_data_flat <= tx_flat;
            vif.start              <= 1'b1;

            @(posedge vif.clk);
            vif.start <= 1'b0;

            @(posedge vif.done);
            @(posedge vif.clk);
        end
    endtask

endclass
