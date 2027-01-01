// SPDX-License-Identifier: Apache-2.0
interface axi_lite_if #(parameter int AW=32,DW=32,IW=0)(input logic clk,rst_n);
  timeunit 1ns; timeprecision 1ps;
  localparam int ID_BITS=IW>0?IW:1;
  logic [AW-1:0] awaddr,araddr;
  logic [2:0] awprot,arprot;
  logic [DW-1:0] wdata,rdata;
  logic [DW/8-1:0] wstrb;
  logic [1:0] bresp,rresp;
  logic [ID_BITS-1:0] awid,arid,bid,rid;
  logic awvalid,awready,wvalid,wready,bvalid,bready;
  logic arvalid,arready,rvalid,rready;

  modport manager(input clk,rst_n,awready,wready,bvalid,bresp,bid,arready,rvalid,rdata,rresp,rid,
      output awaddr,awprot,awid,awvalid,wdata,wstrb,wvalid,bready,araddr,arprot,arid,arvalid,rready);
  modport subordinate(input clk,rst_n,awaddr,awprot,awid,awvalid,wdata,wstrb,wvalid,bready,
      araddr,arprot,arid,arvalid,rready,
      output awready,wready,bvalid,bresp,bid,arready,rvalid,rdata,rresp,rid);
  modport passive(input clk,rst_n,awaddr,awprot,awid,awvalid,awready,wdata,wstrb,wvalid,wready,
      bready,bvalid,bresp,bid,araddr,arprot,arid,arvalid,arready,rready,rvalid,rdata,rresp,rid);

  initial if(AW<1 || AW>64 || !(DW inside {32,64}) || IW<0)
    $fatal(1,"AXI4-Lite pin geometry");
endinterface

// Lite requests project onto single nonexclusive, nonmodifiable AXI beats.
module axi_lite_fixed_attributes #(parameter int DW=32)(axi_wide_if wide);
  timeunit 1ns; timeprecision 1ps;
  assign wide.awlen='0,wide.arlen='0;
  assign wide.awsize=3'($clog2(DW/8)),wide.arsize=3'($clog2(DW/8));
  assign wide.awburst=2'b01,wide.arburst=2'b01;
  assign wide.awlock=0,wide.arlock=0,wide.wlast=1;
  assign wide.awcache='0,wide.arcache='0,wide.awqos='0,wide.arqos='0;
  assign wide.awregion='0,wide.arregion='0;
  assign wide.awuser='0,wide.wuser='0,wide.aruser='0;
endmodule

module axi_lite_manager_link #(parameter int AW=32,DW=32,IW=0)
    (axi_lite_if.manager lite,axi_wide_if wide);
  timeunit 1ns; timeprecision 1ps;
  localparam int ENGINE_AW=AW<12?12:AW;
  localparam int ID_BITS=IW>0?IW:1;
  localparam logic [2:0] SIZE_CODE=3'($clog2(DW/8));
  wire aw_form,ar_form,w_form;
  assign aw_form=
    {wide.awlen,wide.awsize,wide.awlock,wide.awcache,wide.awqos,wide.awregion}
      ==={8'b0,SIZE_CODE,1'b0,12'b0} &&
    (wide.awburst===0 || wide.awburst===1) &&
    !$isunknown(wide.awaddr) && wide.awaddr===ENGINE_AW'(wide.awaddr[AW-1:0]) &&
    (IW!=0 || wide.awid==='0) && wide.awuser==='0;
  assign ar_form=
    {wide.arlen,wide.arsize,wide.arlock,wide.arcache,wide.arqos,wide.arregion}
      ==={8'b0,SIZE_CODE,1'b0,12'b0} &&
    (wide.arburst===0 || wide.arburst===1) &&
    !$isunknown(wide.araddr) && wide.araddr===ENGINE_AW'(wide.araddr[AW-1:0]) &&
    (IW!=0 || wide.arid==='0) && wide.aruser==='0;
  assign w_form=wide.wlast===1 && wide.wuser==='0;

  initial if($bits(lite.awaddr)!=AW || $bits(lite.wdata)!=DW || $bits(lite.awid)!=ID_BITS ||
             $bits(wide.awaddr)!=ENGINE_AW || $bits(wide.wdata)!=DW || $bits(wide.awid)!=ID_BITS)
    $fatal(1,"AXI4-Lite manager link width mismatch");

  assign lite.awaddr=wide.awaddr[AW-1:0],lite.awprot=wide.awprot;
  assign lite.awid=IW?wide.awid:'0,lite.awvalid=wide.awvalid && aw_form;
  assign lite.wdata=wide.wdata,lite.wstrb=wide.wstrb,lite.wvalid=wide.wvalid && w_form;
  assign lite.bready=wide.bready;
  assign lite.araddr=wide.araddr[AW-1:0],lite.arprot=wide.arprot;
  assign lite.arid=IW?wide.arid:'0,lite.arvalid=wide.arvalid && ar_form;
  assign lite.rready=wide.rready;
  assign wide.awready=lite.awready && aw_form,wide.wready=lite.wready && w_form;
  assign wide.bvalid=lite.bvalid,wide.bresp=lite.bresp,wide.bid=IW?lite.bid:'0,wide.buser='0;
  assign wide.arready=lite.arready && ar_form,wide.rvalid=lite.rvalid,wide.rdata=lite.rdata,wide.rresp=lite.rresp;
  assign wide.rid=IW?lite.rid:'0,wide.rlast=1,wide.ruser='0;

  always @(posedge lite.clk) if(lite.rst_n===1) begin
    if(wide.awvalid===1 && !aw_form) $fatal(1,"AXI4-Lite manager issued incompatible AW");
    if(wide.arvalid===1 && !ar_form) $fatal(1,"AXI4-Lite manager issued incompatible AR");
    if(wide.wvalid===1 && !w_form) $fatal(1,"AXI4-Lite manager issued incompatible W");
  end
endmodule

// Store physical IDs while the shared engine schedules each direction as one ID.
module axi_lite_id_fifo #(parameter int IW=1,DEPTH=8)
    (input logic clk,rst_n,push,pop,input logic [IW-1:0] in_id,
     output logic can_push,valid,output logic [IW-1:0] out_id);
  timeunit 1ns; timeprecision 1ps;
  logic [IW-1:0] tags[DEPTH];
  int unsigned head,tail,used;
  assign valid=rst_n===1 && used!=0;
  assign can_push=rst_n===1 && (used<DEPTH || pop);
  assign out_id=valid?tags[head]:'0;
  initial if(DEPTH<1) $fatal(1,"AXI4-Lite ID reflection depth");
  always_ff @(posedge clk or negedge rst_n) begin
    if(rst_n!==1) begin head<=0; tail<=0; used<=0; end
    else begin
      if(push) begin
        tags[tail]<=in_id;
        tail<=(tail==DEPTH-1)?0:tail+1;
      end
      if(pop) head<=(head==DEPTH-1)?0:head+1;
      case({push,pop})
        2'b10:used<=used+1;
        2'b01:used<=used-1;
        default: ;
      endcase
    end
  end
endmodule

module axi_lite_target_link #(parameter int AW=32,DW=32,IW=0,ID_DEPTH=8)
    (axi_lite_if.subordinate lite,axi_wide_if wide);
  timeunit 1ns; timeprecision 1ps;
  localparam int ENGINE_AW=AW<12?12:AW;
  localparam int ID_BITS=IW>0?IW:1;
  wire aw_slot,ar_slot,b_tag,r_tag;
  axi_lite_fixed_attributes #(DW) attrs(wide);

  initial if($bits(lite.awaddr)!=AW || $bits(lite.wdata)!=DW || $bits(lite.awid)!=ID_BITS ||
             $bits(wide.awaddr)!=ENGINE_AW || $bits(wide.wdata)!=DW || $bits(wide.awid)!=1)
    $fatal(1,"AXI4-Lite target link width mismatch");

  if(IW>0) begin : reflect_id
    axi_lite_id_fifo #(ID_BITS,ID_DEPTH) writes(lite.clk,lite.rst_n,
        lite.awvalid && lite.awready,lite.bvalid && lite.bready,lite.awid,aw_slot,b_tag,lite.bid);
    axi_lite_id_fifo #(ID_BITS,ID_DEPTH) reads(lite.clk,lite.rst_n,
        lite.arvalid && lite.arready,lite.rvalid && lite.rready,lite.arid,ar_slot,r_tag,lite.rid);
  end else begin : implicit_id
    assign aw_slot=1,ar_slot=1,b_tag=1,r_tag=1;
    assign lite.bid='0,lite.rid='0;
  end

  assign wide.awaddr=ENGINE_AW'(lite.awaddr),wide.awprot=lite.awprot,wide.awid='0;
  assign wide.awvalid=lite.awvalid && aw_slot, lite.awready=wide.awready && aw_slot;
  assign wide.wdata=lite.wdata,wide.wstrb=lite.wstrb,wide.wvalid=lite.wvalid,lite.wready=wide.wready;
  assign wide.bready=lite.bready && b_tag,lite.bvalid=wide.bvalid && b_tag;
  assign lite.bresp=wide.bresp === 2'b01 ? 2'b10 : wide.bresp;
  assign wide.araddr=ENGINE_AW'(lite.araddr),wide.arprot=lite.arprot,wide.arid='0;
  assign wide.arvalid=lite.arvalid && ar_slot,lite.arready=wide.arready && ar_slot;
  assign wide.rready=lite.rready && r_tag,lite.rvalid=wide.rvalid && r_tag;
  assign lite.rdata=wide.rdata,lite.rresp=wide.rresp === 2'b01 ? 2'b10 : wide.rresp;
endmodule

module axi_lite_monitor_link #(parameter int AW=32,DW=32,IW=0,parameter bit CHECK=1)
    (axi_lite_if.passive lite,axi_wide_if wide);
  timeunit 1ns; timeprecision 1ps;
  localparam int ENGINE_AW=AW<12?12:AW;
  localparam int ID_BITS=IW>0?IW:1;
  axi_lite_fixed_attributes #(DW) attrs(wide);

  initial if($bits(lite.awaddr)!=AW || $bits(lite.wdata)!=DW || $bits(lite.awid)!=ID_BITS ||
             $bits(wide.awaddr)!=ENGINE_AW || $bits(wide.wdata)!=DW || $bits(wide.awid)!=ID_BITS)
    $fatal(1,"AXI4-Lite passive link width mismatch");

  assign wide.awaddr=ENGINE_AW'(lite.awaddr),wide.awprot=lite.awprot,wide.awid=IW?lite.awid:'0;
  assign wide.awvalid=lite.awvalid,wide.awready=lite.awready;
  assign wide.wdata=lite.wdata,wide.wstrb=lite.wstrb,wide.wvalid=lite.wvalid,wide.wready=lite.wready;
  assign wide.bready=lite.bready,wide.bvalid=lite.bvalid,wide.bresp=lite.bresp;
  assign wide.bid=IW?lite.bid:'0,wide.buser='0;
  assign wide.araddr=ENGINE_AW'(lite.araddr),wide.arprot=lite.arprot,wide.arid=IW?lite.arid:'0;
  assign wide.arvalid=lite.arvalid,wide.arready=lite.arready;
  assign wide.rready=lite.rready,wide.rvalid=lite.rvalid,wide.rdata=lite.rdata,wide.rresp=lite.rresp;
  assign wide.rid=IW?lite.rid:'0,wide.rlast=1,wide.ruser='0;

  if(CHECK) begin : check_order
    logic [ID_BITS-1:0] writes[$],reads[$];
    longint unsigned w_pending;
    always @(posedge lite.clk or negedge lite.rst_n) begin
      if(lite.rst_n!==1) begin
        writes.delete(); reads.delete(); w_pending=0;
      end else begin
        // Responses must refer to requests accepted on an earlier edge.
        if(lite.bvalid===1) begin
          if(!writes.size() || !w_pending) $error("AXI4-Lite B before AW and W");
          else if(IW && ($isunknown(lite.bid) || lite.bid!==writes[0]))
            $error("AXI4-Lite B ID reflection or order");
          if($isunknown(lite.bresp) || lite.bresp===2'b01) $error("AXI4-Lite illegal BRESP");
          if(lite.bready===1 && writes.size() && w_pending) begin
            void'(writes.pop_front()); w_pending--;
          end
        end
        if(lite.rvalid===1) begin
          if(!reads.size()) $error("AXI4-Lite R before AR");
          else if(IW && ($isunknown(lite.rid) || lite.rid!==reads[0]))
            $error("AXI4-Lite R ID reflection or order");
          if($isunknown(lite.rresp) || lite.rresp===2'b01) $error("AXI4-Lite illegal RRESP");
          if(lite.rready===1 && reads.size()) void'(reads.pop_front());
        end
        if(lite.awvalid===1 && lite.awready===1) writes.push_back(wide.awid);
        if(lite.wvalid===1 && lite.wready===1) w_pending++;
        if(lite.arvalid===1 && lite.arready===1) reads.push_back(wide.arid);
      end
    end
  end
endmodule
