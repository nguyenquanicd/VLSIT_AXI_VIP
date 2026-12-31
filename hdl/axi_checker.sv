interface axi_checker(
  input logic [2:0] awprot,arprot,
  input logic [3:0] awcache,arcache,awqos,arqos,awregion,arregion,
  input logic awlock,arlock,
  input logic clk,
  input logic rst_n,
  input logic [31:0] awaddr,
  input logic awvalid,
  input logic [7:0] awlen,
  input logic [2:0] awsize,
  input logic [1:0] awburst,
  input logic [3:0] awid,
  input logic wvalid,
  input logic [31:0] wdata,
  input logic [3:0] wstrb,
  input logic wlast,
  input logic bready,
  input logic arvalid,
  input logic [31:0] araddr,
  input logic [7:0] arlen,
  input logic [2:0] arsize,
  input logic [1:0] arburst,
  input logic [3:0] arid,
  input logic rready,
  input logic awready,
  input logic wready,
  input logic bvalid,
  input logic [1:0] bresp,
  input logic [3:0] bid,
  input logic arready,
  input logic rvalid,
  input logic [31:0] rdata,
  input logic [1:0] rresp,
  input logic rlast,
  input logic [3:0] rid
);
  timeunit 1ns; timeprecision 1ps;
  a_axi_001: assert property (@(posedge clk) disable iff (rst_n!==1'b1)
    wvalid && !wready |=> wvalid && $stable({wdata,wstrb,wlast})) else $error(axi_chk_pkg::CHECK_ID);
  c_axi_activity: cover property (@(posedge clk) disable iff (rst_n!==1'b1)
    (awvalid && awready) || (wvalid && wready) || (bvalid && bready) || (arvalid && arready) || (rvalid && rready));
  a_axi_002: assert property (@(posedge clk) disable iff (rst_n!==1'b1)
    (awvalid) |-> (awburst inside {0,1,2})) else $error(axi_chk_pkg::FAULT_ID);
  c_axi_fault_condition: cover property (@(posedge clk) disable iff (rst_n!==1'b1)
    (awvalid));
  a_aw_hold: assert property (@(posedge clk) disable iff(rst_n!==1)
    awvalid && !awready |=> awvalid && $stable({awid,awaddr,awlen,awsize,awburst,awprot,awcache,awqos,awregion,awlock}))
    else $error("AXI_AW_STALL");
  c_aw_stall: cover property (@(posedge clk) disable iff(rst_n!==1)
    awvalid && !awready);
  a_ar_hold: assert property (@(posedge clk) disable iff(rst_n!==1)
    arvalid && !arready |=> arvalid && $stable({arid,araddr,arlen,arsize,arburst,arprot,arcache,arqos,arregion,arlock}))
    else $error("AXI_AR_STALL");
  c_ar_stall: cover property (@(posedge clk) disable iff(rst_n!==1)
    arvalid && !arready);
  a_r_hold: assert property (@(posedge clk) disable iff(rst_n!==1)
    rvalid && !rready |=> rvalid && $stable({rid,rdata,rresp,rlast}))
    else $error("AXI_R_STALL");
  c_r_stall: cover property (@(posedge clk) disable iff(rst_n!==1)
    rvalid && !rready);
  a_b_hold: assert property (@(posedge clk) disable iff(rst_n!==1)
    bvalid && !bready |=> bvalid && $stable({bid,bresp}))
    else $error("AXI_B_STALL");
  c_b_stall: cover property (@(posedge clk) disable iff(rst_n!==1)
    bvalid && !bready);

  // Opt in before releasing reset. These checks assume connected pins.
  bit strict_pins=0;
  a_axi_handshake: assert property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (1) |-> (!$isunknown({awvalid,awready,wvalid,wready,bvalid,bready,arvalid,arready,rvalid,rready}))) else $error("AXI_PIN_HANDSHAKE");
  c_axi_handshake_trigger: cover property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (1));
  a_axi_aw_control: assert property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (awvalid) |-> (!$isunknown({awaddr,awid,awsize,awlen,awburst,awlock,awprot,awcache,awregion,awqos}) && awsize<=2)) else $error("AXI_PIN_AW_CONTROL");
  c_axi_aw_control_trigger: cover property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (awvalid));
  a_axi_ar_control: assert property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (arvalid) |-> (!$isunknown({araddr,arid,arsize,arlen,arburst,arlock,arprot,arcache,arregion,arqos}) && arsize<=2 && arburst!=3)) else $error("AXI_PIN_AR_CONTROL");
  c_axi_ar_control_trigger: cover property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (arvalid));
  a_axi_write_lanes: assert property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (wvalid) |-> (!$isunknown({wlast,wstrb}) && !$isunknown(wdata & {{8{wstrb[3]}},{8{wstrb[2]}},{8{wstrb[1]}},{8{wstrb[0]}}}))) else $error("AXI_PIN_WRITE_LANES");
  c_axi_write_lanes_trigger: cover property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (wvalid));
  a_axi_response_b: assert property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (bvalid) |-> (!$isunknown({bid,bresp}))) else $error("AXI_PIN_RESPONSE_B");
  c_axi_response_b_trigger: cover property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (bvalid));
  a_axi_response_r: assert property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (rvalid) |-> (!$isunknown({rid,rresp,rlast}))) else $error("AXI_PIN_RESPONSE_R");
  c_axi_response_r_trigger: cover property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (rvalid));
endinterface
