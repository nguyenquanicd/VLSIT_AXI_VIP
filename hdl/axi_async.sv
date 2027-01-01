// SPDX-License-Identifier: Apache-2.0
// Independent AXI packet channels cross clock domains without interpreting transactions.

module axi_cdc_reset #(
  parameter int SYNC_STAGES=2
)(
  input logic upstream_clk,upstream_rst_n,downstream_clk,downstream_rst_n,
  output wire upstream_link_rst_n,downstream_link_rst_n
);
  timeunit 1ns; timeprecision 1ps;
  localparam int STAGES=SYNC_STAGES<2 ? 2 : SYNC_STAGES;
  wire common_reset_n=upstream_rst_n && downstream_rst_n;
  (* ASYNC_REG = "TRUE" *) logic [STAGES-1:0] upstream_release='0,downstream_release='0;

  initial if(SYNC_STAGES<2) $fatal(1,"AXI CDC requires at least two synchronization stages");

  always_ff @(posedge upstream_clk or negedge common_reset_n) begin
    if(!common_reset_n) upstream_release<='0;
    else upstream_release<={upstream_release[STAGES-2:0],1'b1};
  end

  always_ff @(posedge downstream_clk or negedge common_reset_n) begin
    if(!common_reset_n) downstream_release<='0;
    else downstream_release<={downstream_release[STAGES-2:0],1'b1};
  end

  assign upstream_link_rst_n=common_reset_n && upstream_release[STAGES-1];
  assign downstream_link_rst_n=common_reset_n && downstream_release[STAGES-1];
endmodule


module axi_cdc_fifo #(
  parameter int WIDTH=1,DEPTH=4,SYNC_STAGES=2
)(
  input logic write_clk,write_rst_n,write_valid,
  input logic [WIDTH-1:0] write_payload,
  output wire write_ready,
  input logic read_clk,read_rst_n,read_ready,
  output wire read_valid,
  output wire [WIDTH-1:0] read_payload
);
  timeunit 1ns; timeprecision 1ps;
  localparam int INDEX_BITS=DEPTH>=2 ? $clog2(DEPTH) : 1;
  localparam int STAGES=SYNC_STAGES<2 ? 2 : SYNC_STAGES;
  typedef logic [INDEX_BITS:0] pointer_t;
  localparam pointer_t FULL_MASK={2'b11,{(INDEX_BITS-1){1'b0}}};
  logic [WIDTH-1:0] storage[DEPTH];
  pointer_t write_ptr,read_ptr,write_gray,read_gray;
  (* ASYNC_REG = "TRUE" *) pointer_t write_seen[STAGES],read_seen[STAGES];

  initial if(WIDTH<1 || DEPTH<2 || (DEPTH & (DEPTH-1)) || SYNC_STAGES<2)
    $fatal(1,"Invalid AXI CDC FIFO geometry");

  function automatic pointer_t gray(input pointer_t value);
    return value ^ (value >> 1);
  endfunction

  assign write_ready=write_rst_n && write_gray!=(read_seen[STAGES-1] ^ FULL_MASK);
  assign read_valid=read_rst_n && read_gray!=write_seen[STAGES-1];
  assign read_payload=read_valid ? storage[read_ptr[INDEX_BITS-1:0]] : '0;

  always_ff @(posedge write_clk or negedge write_rst_n) begin
    if(!write_rst_n) begin
      write_ptr<='0; write_gray<='0;
      foreach(read_seen[i]) read_seen[i]<='0;
    end else begin
      read_seen[0]<=read_gray;
      for(int n=1;n<STAGES;n++) read_seen[n]<=read_seen[n-1];
      if(write_valid && write_ready) begin
        storage[write_ptr[INDEX_BITS-1:0]]<=write_payload;
        write_ptr<=write_ptr+1'b1;
        write_gray<=gray(write_ptr+1'b1);
      end
    end
  end

  always_ff @(posedge read_clk or negedge read_rst_n) begin
    if(!read_rst_n) begin
      read_ptr<='0; read_gray<='0;
      foreach(write_seen[i]) write_seen[i]<='0;
    end else begin
      write_seen[0]<=write_gray;
      for(int n=1;n<STAGES;n++) write_seen[n]<=write_seen[n-1];
      if(read_valid && read_ready) begin
        read_ptr<=read_ptr+1'b1;
        read_gray<=gray(read_ptr+1'b1);
      end
    end
  end
endmodule


module axi_lite_async_link #(
  parameter int AW=32,DW=32,IW=0,
  parameter int AW_DEPTH=4,W_DEPTH=4,B_DEPTH=4,AR_DEPTH=4,R_DEPTH=4,SYNC_STAGES=2
)(
  axi_lite_if upstream,downstream,
  output wire upstream_link_rst_n,downstream_link_rst_n
);
  timeunit 1ns; timeprecision 1ps;
  localparam int ID_BITS=IW>0 ? IW : 1;

  initial begin
    if(upstream.AW!=AW || upstream.DW!=DW || upstream.IW!=IW ||
       downstream.AW!=AW || downstream.DW!=DW || downstream.IW!=IW)
      $fatal(1,"AXI4-Lite asynchronous link port geometry mismatch");
  end

  axi_cdc_reset #(.SYNC_STAGES(SYNC_STAGES)) reset_link(
    .upstream_clk(upstream.clk),.upstream_rst_n(upstream.rst_n),
    .downstream_clk(downstream.clk),.downstream_rst_n(downstream.rst_n),
    .upstream_link_rst_n(upstream_link_rst_n),.downstream_link_rst_n(downstream_link_rst_n)
  );

  axi_cdc_fifo #(.WIDTH(AW+3+ID_BITS),.DEPTH(AW_DEPTH),.SYNC_STAGES(SYNC_STAGES)) aw_fifo(
    .write_clk(upstream.clk),.write_rst_n(upstream_link_rst_n),
    .write_valid(upstream.awvalid),.write_ready(upstream.awready),
    .write_payload({upstream.awaddr,upstream.awprot,(IW>0 ? upstream.awid : ID_BITS'(0))}),
    .read_clk(downstream.clk),.read_rst_n(downstream_link_rst_n),
    .read_valid(downstream.awvalid),.read_ready(downstream.awready),
    .read_payload({downstream.awaddr,downstream.awprot,downstream.awid})
  );

  axi_cdc_fifo #(.WIDTH(DW+DW/8),.DEPTH(W_DEPTH),.SYNC_STAGES(SYNC_STAGES)) w_fifo(
    .write_clk(upstream.clk),.write_rst_n(upstream_link_rst_n),
    .write_valid(upstream.wvalid),.write_ready(upstream.wready),
    .write_payload({upstream.wdata,upstream.wstrb}),
    .read_clk(downstream.clk),.read_rst_n(downstream_link_rst_n),
    .read_valid(downstream.wvalid),.read_ready(downstream.wready),
    .read_payload({downstream.wdata,downstream.wstrb})
  );

  axi_cdc_fifo #(.WIDTH(2+ID_BITS),.DEPTH(B_DEPTH),.SYNC_STAGES(SYNC_STAGES)) b_fifo(
    .write_clk(downstream.clk),.write_rst_n(downstream_link_rst_n),
    .write_valid(downstream.bvalid),.write_ready(downstream.bready),
    .write_payload({downstream.bresp,(IW>0 ? downstream.bid : ID_BITS'(0))}),
    .read_clk(upstream.clk),.read_rst_n(upstream_link_rst_n),
    .read_valid(upstream.bvalid),.read_ready(upstream.bready),
    .read_payload({upstream.bresp,upstream.bid})
  );

  axi_cdc_fifo #(.WIDTH(AW+3+ID_BITS),.DEPTH(AR_DEPTH),.SYNC_STAGES(SYNC_STAGES)) ar_fifo(
    .write_clk(upstream.clk),.write_rst_n(upstream_link_rst_n),
    .write_valid(upstream.arvalid),.write_ready(upstream.arready),
    .write_payload({upstream.araddr,upstream.arprot,(IW>0 ? upstream.arid : ID_BITS'(0))}),
    .read_clk(downstream.clk),.read_rst_n(downstream_link_rst_n),
    .read_valid(downstream.arvalid),.read_ready(downstream.arready),
    .read_payload({downstream.araddr,downstream.arprot,downstream.arid})
  );

  axi_cdc_fifo #(.WIDTH(DW+2+ID_BITS),.DEPTH(R_DEPTH),.SYNC_STAGES(SYNC_STAGES)) r_fifo(
    .write_clk(downstream.clk),.write_rst_n(downstream_link_rst_n),
    .write_valid(downstream.rvalid),.write_ready(downstream.rready),
    .write_payload({downstream.rdata,downstream.rresp,(IW>0 ? downstream.rid : ID_BITS'(0))}),
    .read_clk(upstream.clk),.read_rst_n(upstream_link_rst_n),
    .read_valid(upstream.rvalid),.read_ready(upstream.rready),
    .read_payload({upstream.rdata,upstream.rresp,upstream.rid})
  );
endmodule


module axi_async_link #(
  parameter int AW=40,DW=128,IW=8,AWUW=0,WUW=0,BUW=0,ARUW=0,RUW=0,
  parameter int AW_DEPTH=4,W_DEPTH=4,B_DEPTH=4,AR_DEPTH=4,R_DEPTH=4,SYNC_STAGES=2
)(
  axi_wide_if upstream,downstream,
  output wire upstream_link_rst_n,downstream_link_rst_n
);
  timeunit 1ns; timeprecision 1ps;
  localparam int A_WRITE_USER_BITS=AWUW>0 ? AWUW : 1;
  localparam int WRITE_DATA_USER_BITS=WUW>0 ? WUW : 1;
  localparam int WRITE_RESPONSE_USER_BITS=BUW>0 ? BUW : 1;
  localparam int A_READ_USER_BITS=ARUW>0 ? ARUW : 1;
  localparam int READ_DATA_USER_BITS=RUW>0 ? RUW : 1;
  localparam int ADDRESS_CONTROL_BITS=8+3+2+1+4+3+4+4;

  initial begin
    if(upstream.AW!=AW || upstream.DW!=DW || upstream.IW!=IW ||
       downstream.AW!=AW || downstream.DW!=DW || downstream.IW!=IW ||
       {upstream.AWUW,upstream.WUW,upstream.BUW,upstream.ARUW,upstream.RUW}!==
       {AWUW,WUW,BUW,ARUW,RUW} ||
       {downstream.AWUW,downstream.WUW,downstream.BUW,downstream.ARUW,downstream.RUW}!==
       {AWUW,WUW,BUW,ARUW,RUW})
      $fatal(1,"AXI4 asynchronous link port geometry mismatch");
  end

  axi_cdc_reset #(.SYNC_STAGES(SYNC_STAGES)) reset_link(
    .upstream_clk(upstream.clk),.upstream_rst_n(upstream.rst_n),
    .downstream_clk(downstream.clk),.downstream_rst_n(downstream.rst_n),
    .upstream_link_rst_n(upstream_link_rst_n),.downstream_link_rst_n(downstream_link_rst_n)
  );

  axi_cdc_fifo #(.WIDTH(AW+IW+ADDRESS_CONTROL_BITS+A_WRITE_USER_BITS),.DEPTH(AW_DEPTH),.SYNC_STAGES(SYNC_STAGES)) aw_fifo(
    .write_clk(upstream.clk),.write_rst_n(upstream_link_rst_n),
    .write_valid(upstream.awvalid),.write_ready(upstream.awready),
    .write_payload({upstream.awaddr,upstream.awid,upstream.awlen,upstream.awsize,upstream.awburst,upstream.awlock,
                    upstream.awcache,upstream.awprot,upstream.awqos,upstream.awregion,(AWUW>0 ? upstream.awuser : A_WRITE_USER_BITS'(0))}),
    .read_clk(downstream.clk),.read_rst_n(downstream_link_rst_n),
    .read_valid(downstream.awvalid),.read_ready(downstream.awready),
    .read_payload({downstream.awaddr,downstream.awid,downstream.awlen,downstream.awsize,downstream.awburst,downstream.awlock,
                    downstream.awcache,downstream.awprot,downstream.awqos,downstream.awregion,downstream.awuser})
  );

  axi_cdc_fifo #(.WIDTH(DW+DW/8+1+WRITE_DATA_USER_BITS),.DEPTH(W_DEPTH),.SYNC_STAGES(SYNC_STAGES)) w_fifo(
    .write_clk(upstream.clk),.write_rst_n(upstream_link_rst_n),
    .write_valid(upstream.wvalid),.write_ready(upstream.wready),
    .write_payload({upstream.wdata,upstream.wstrb,
                    upstream.wlast,(WUW>0 ? upstream.wuser : WRITE_DATA_USER_BITS'(0))}),
    .read_clk(downstream.clk),.read_rst_n(downstream_link_rst_n),
    .read_valid(downstream.wvalid),.read_ready(downstream.wready),
    .read_payload({downstream.wdata,downstream.wstrb,downstream.wlast,downstream.wuser})
  );

  axi_cdc_fifo #(.WIDTH(IW+2+WRITE_RESPONSE_USER_BITS),.DEPTH(B_DEPTH),.SYNC_STAGES(SYNC_STAGES)) b_fifo(
    .write_clk(downstream.clk),.write_rst_n(downstream_link_rst_n),
    .write_valid(downstream.bvalid),.write_ready(downstream.bready),
    .write_payload({downstream.bid,downstream.bresp,
                    (BUW>0 ? downstream.buser : WRITE_RESPONSE_USER_BITS'(0))}),
    .read_clk(upstream.clk),.read_rst_n(upstream_link_rst_n),
    .read_valid(upstream.bvalid),.read_ready(upstream.bready),
    .read_payload({upstream.bid,upstream.bresp,upstream.buser})
  );

  axi_cdc_fifo #(.WIDTH(AW+IW+ADDRESS_CONTROL_BITS+A_READ_USER_BITS),.DEPTH(AR_DEPTH),.SYNC_STAGES(SYNC_STAGES)) ar_fifo(
    .write_clk(upstream.clk),.write_rst_n(upstream_link_rst_n),
    .write_valid(upstream.arvalid),.write_ready(upstream.arready),
    .write_payload({upstream.araddr,upstream.arid,upstream.arlen,upstream.arsize,upstream.arburst,upstream.arlock,
                    upstream.arcache,upstream.arprot,upstream.arqos,upstream.arregion,(ARUW>0 ? upstream.aruser : A_READ_USER_BITS'(0))}),
    .read_clk(downstream.clk),.read_rst_n(downstream_link_rst_n),
    .read_valid(downstream.arvalid),.read_ready(downstream.arready),
    .read_payload({downstream.araddr,downstream.arid,downstream.arlen,downstream.arsize,downstream.arburst,downstream.arlock,
                    downstream.arcache,downstream.arprot,downstream.arqos,downstream.arregion,downstream.aruser})
  );

  axi_cdc_fifo #(.WIDTH(IW+DW+2+1+READ_DATA_USER_BITS),.DEPTH(R_DEPTH),.SYNC_STAGES(SYNC_STAGES)) r_fifo(
    .write_clk(downstream.clk),.write_rst_n(downstream_link_rst_n),
    .write_valid(downstream.rvalid),.write_ready(downstream.rready),
    .write_payload({downstream.rid,downstream.rdata,downstream.rresp,
                    downstream.rlast,(RUW>0 ? downstream.ruser : READ_DATA_USER_BITS'(0))}),
    .read_clk(upstream.clk),.read_rst_n(upstream_link_rst_n),
    .read_valid(upstream.rvalid),.read_ready(upstream.rready),
    .read_payload({upstream.rid,upstream.rdata,upstream.rresp,upstream.rlast,upstream.ruser})
  );
endmodule


module axi_to_lite_async #(
  parameter int AW=40,DW=128,IW=8,LAW=AW,LDW=32,LIW=0,
  parameter int AW_DEPTH=4,W_DEPTH=4,B_DEPTH=4,AR_DEPTH=4,R_DEPTH=4,SYNC_STAGES=2,
  parameter bit ALIGN_LITE_ADDRESSES=(DW<LDW),
  parameter bit TRANSLATE_ADDRESS=0,
  parameter logic [AW-1:0] FULL_BASE='0,
  parameter logic [AW:0] FULL_LIMIT=65'd1<<AW,
  parameter logic [LAW-1:0] LITE_BASE='0
)(
  axi_wide_if full,
  axi_lite_if lite,
  output wire full_link_rst_n,lite_link_rst_n
);
  timeunit 1ns; timeprecision 1ps;
  axi_lite_if #(LAW,LDW,LIW) local_lite(full.clk,full_link_rst_n);

  axi_cdc_reset #(.SYNC_STAGES(SYNC_STAGES)) converter_reset(
    .upstream_clk(full.clk),.upstream_rst_n(full.rst_n),
    .downstream_clk(lite.clk),.downstream_rst_n(lite.rst_n),
    .upstream_link_rst_n(full_link_rst_n),.downstream_link_rst_n()
  );

  axi_to_lite #(.AW(AW),.DW(DW),.IW(IW),.LAW(LAW),.LDW(LDW),.LIW(LIW),
                .ALIGN_LITE_ADDRESSES(ALIGN_LITE_ADDRESSES),.TRANSLATE_ADDRESS(TRANSLATE_ADDRESS),
                .FULL_BASE(FULL_BASE),.FULL_LIMIT(FULL_LIMIT),.LITE_BASE(LITE_BASE))
    converter(full,local_lite);

  axi_lite_async_link #(
    .AW(LAW),.DW(LDW),.IW(LIW),.AW_DEPTH(AW_DEPTH),.W_DEPTH(W_DEPTH),
    .B_DEPTH(B_DEPTH),.AR_DEPTH(AR_DEPTH),.R_DEPTH(R_DEPTH),.SYNC_STAGES(SYNC_STAGES)
  ) crossing(
    .upstream(local_lite),.downstream(lite),
    .upstream_link_rst_n(),.downstream_link_rst_n(lite_link_rst_n)
  );
endmodule


// Project native Lite manager traffic onto the burst converter's single-beat path.
module axi_lite_width_adapter #(
  parameter int UAW=32,UDW=32,UIW=0,DAW=UAW,DDW=64,DIW=0,
  parameter bit ASYNC=0,ALIGN_LITE_ADDRESSES=(UDW<DDW),
  parameter int AW_DEPTH=4,W_DEPTH=4,B_DEPTH=4,AR_DEPTH=4,R_DEPTH=4,SYNC_STAGES=2,
  parameter bit TRANSLATE_ADDRESS=0,
  parameter logic [UAW-1:0] FULL_BASE='0,
  parameter logic [UAW:0] FULL_LIMIT=65'd1<<UAW,
  parameter logic [DAW-1:0] LITE_BASE='0
)(
  axi_lite_if upstream,downstream,
  output wire upstream_link_rst_n,downstream_link_rst_n
);
  timeunit 1ns; timeprecision 1ps;
  localparam int FULL_AW=UAW<12 ? 12 : UAW;
  localparam int FULL_IW=UIW>0 ? UIW : 1;
  axi_wide_if #(FULL_AW,UDW,FULL_IW) command_bus(upstream.clk,upstream.rst_n);
  axi_lite_fixed_attributes #(UDW) fixed_attributes(command_bus);

  initial if(upstream.AW!=UAW || upstream.DW!=UDW || upstream.IW!=UIW ||
             downstream.AW!=DAW || downstream.DW!=DDW || downstream.IW!=DIW)
    $fatal(1,"AXI4-Lite width adapter port geometry mismatch");

  assign command_bus.awaddr=FULL_AW'(upstream.awaddr),command_bus.awprot=upstream.awprot;
  assign command_bus.awid=UIW ? upstream.awid : '0;
  assign command_bus.awvalid=upstream.awvalid,upstream.awready=command_bus.awready;
  assign command_bus.wdata=upstream.wdata,command_bus.wstrb=upstream.wstrb;
  assign command_bus.wvalid=upstream.wvalid,upstream.wready=command_bus.wready;
  assign upstream.bresp=command_bus.bresp,upstream.bid=UIW ? command_bus.bid : '0;
  assign upstream.bvalid=command_bus.bvalid,command_bus.bready=upstream.bready;
  assign command_bus.araddr=FULL_AW'(upstream.araddr),command_bus.arprot=upstream.arprot;
  assign command_bus.arid=UIW ? upstream.arid : '0;
  assign command_bus.arvalid=upstream.arvalid,upstream.arready=command_bus.arready;
  assign upstream.rdata=command_bus.rdata,upstream.rresp=command_bus.rresp;
  assign upstream.rid=UIW ? command_bus.rid : '0;
  assign upstream.rvalid=command_bus.rvalid,command_bus.rready=upstream.rready;

  if(ASYNC) begin : independent_clocks
    axi_to_lite_async #(
      .AW(FULL_AW),.DW(UDW),.IW(FULL_IW),.LAW(DAW),.LDW(DDW),.LIW(DIW),
      .AW_DEPTH(AW_DEPTH),.W_DEPTH(W_DEPTH),.B_DEPTH(B_DEPTH),.AR_DEPTH(AR_DEPTH),
      .R_DEPTH(R_DEPTH),.SYNC_STAGES(SYNC_STAGES),.ALIGN_LITE_ADDRESSES(ALIGN_LITE_ADDRESSES),
      .TRANSLATE_ADDRESS(TRANSLATE_ADDRESS),.FULL_BASE(FULL_AW'(FULL_BASE)),
      .FULL_LIMIT((FULL_AW+1)'(FULL_LIMIT)),.LITE_BASE(LITE_BASE)
    ) converter(command_bus,downstream,upstream_link_rst_n,downstream_link_rst_n);
  end else begin : common_clock
    assign upstream_link_rst_n=upstream.rst_n && downstream.rst_n;
    assign downstream_link_rst_n=upstream_link_rst_n;
    axi_to_lite #(
      .AW(FULL_AW),.DW(UDW),.IW(FULL_IW),.LAW(DAW),.LDW(DDW),.LIW(DIW),
      .ALIGN_LITE_ADDRESSES(ALIGN_LITE_ADDRESSES),.TRANSLATE_ADDRESS(TRANSLATE_ADDRESS),
      .FULL_BASE(FULL_AW'(FULL_BASE)),.FULL_LIMIT((FULL_AW+1)'(FULL_LIMIT)),.LITE_BASE(LITE_BASE)
    ) converter(command_bus,downstream);
  end
endmodule
