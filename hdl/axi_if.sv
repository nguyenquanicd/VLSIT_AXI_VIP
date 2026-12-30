// SPDX-License-Identifier: Apache-2.0
interface axi_if(input logic clk, rst_n);
  timeunit 1ns; timeprecision 1ps;
  // Only the active agent calls idle and transfer. Wire inputs to external pins.
  logic [31:0] awaddr;
  logic awvalid;
  logic [7:0] awlen;
  logic [2:0] awsize;
  logic [1:0] awburst;
  logic [3:0] awid;
  logic wvalid;
  logic [31:0] wdata;
  logic [3:0] wstrb;
  logic wlast;
  logic bready;
  logic arvalid;
  logic [31:0] araddr;
  logic [7:0] arlen;
  logic [2:0] arsize;
  logic [1:0] arburst;
  logic [3:0] arid;
  logic rready;
  wire awready;
  wire wready;
  wire bvalid;
  wire [1:0] bresp;
  wire [3:0] bid;
  wire arready;
  wire rvalid;
  wire [31:0] rdata;
  wire [1:0] rresp;
  wire rlast;
  wire [3:0] rid;
  logic [2:0] awprot;
  logic [3:0] awcache;
  logic [3:0] awqos;
  logic [3:0] awregion;
  logic awlock;
  logic [2:0] arprot;
  logic [3:0] arcache;
  logic [3:0] arqos;
  logic [3:0] arregion;
  logic arlock;
  modport peer(input awprot, awcache, awqos, awregion, awlock, arprot, arcache, arqos, arregion, arlock, awaddr, awvalid, awlen, awsize, awburst, awid, wvalid, wdata, wstrb, wlast, bready, arvalid, araddr, arlen, arsize, arburst, arid, rready, output awready, wready, bvalid, bresp, bid, arready, rvalid, rdata, rresp, rlast, rid);
  task automatic tick(); @(negedge clk); endtask
  task automatic sample_edge(); @(posedge clk); endtask

  task automatic idle();
    awprot='0; awcache='0; awqos='0; awregion='0; awlock='0; arprot='0; arcache='0; arqos='0; arregion='0; arlock='0;
    awaddr='0; awvalid='0; awlen='0; awsize='0; awburst='0; awid='0; wvalid='0; wdata='0; wstrb='0; wlast='0; bready='0; arvalid='0; araddr='0; arlen='0; arsize='0; arburst='0; arid='0; rready='0; 
  endtask
  task automatic transfer(
    input bit [31:0] addr,
    input bit [31:0] data,
    input bit write,
    output logic [31:0] result);
    result='0;
    awid=0; arid=0; awlen=0; arlen=0; awcache=0; arcache=0; awprot=0; arprot=0; awregion=0; arregion=0; awqos=0; arqos=0;
    if (addr[1:0]!=0) $fatal(1,"Unaligned address");
    if (write) begin
      awaddr=addr; awsize=2; awburst=1; awvalid=1;
      wdata=data; wstrb=15; wlast=1; wvalid=1;
      fork
        begin do sample_edge(); while (awready!==1); tick(); awvalid=0; end
        begin do sample_edge(); while (wready!==1); tick(); wvalid=0; end
      join
      bready=1; do sample_edge(); while (bvalid!==1);
      if ({bid,bresp} !== '0) $error("AXI write response");
      tick(); bready=0;
    end else begin
      araddr=addr; arsize=2; arburst=1; arvalid=1;
      do sample_edge(); while (arready!==1);
      tick(); arvalid=0; rready=1;
      do sample_edge(); while (rvalid!==1);
      result=rdata;
      if ({rid,rresp,rlast} !== 7'd1) $error("AXI read response");
      tick(); rready=0;
    end
  endtask
  clocking mon @(posedge clk);
    default input #1step;
    input rst_n, awprot, awcache, awqos, awregion, awlock, arprot, arcache, arqos, arregion, arlock, awaddr, awvalid, awlen, awsize, awburst, awid, wvalid, wdata, wstrb, wlast, bready, arvalid, araddr, arlen, arsize, arburst, arid, rready, awready, wready, bvalid, bresp, bid, arready, rvalid, rdata, rresp, rlast, rid;
  endclocking
  axi_checker u_checker (.*);
  `include "axi_block.svh"
endinterface
