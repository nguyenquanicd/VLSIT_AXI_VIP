// SPDX-License-Identifier: Apache-2.0
package axi_responder_pkg;
  timeunit 1ns; timeprecision 1ps;
  class packet;
    bit [63:0] address;
    bit [31:0] id,meta,code;
    bit write;
    int unsigned delay_cycles,count;
    logic [31:0] data[$],mask[$],side[$];
    function logic [31:0] word(int unsigned i);
      return i<data.size()?data[i]:0;
    endfunction
    function logic [31:0] strobe(int unsigned i);
      return i<mask.size()?mask[i]:'1;
    endfunction
    function logic [31:0] aux(int unsigned i);
      return i<side.size()?side[i]:0;
    endfunction
  endclass
endpackage

interface axi_responder_if  (
  input logic clk,rst_n,
  input logic [31:0] awaddr,araddr,wdata, input logic [3:0] awid,arid,wstrb,
  input logic [7:0] awlen,arlen,input logic [2:0] awsize,arsize,
  input logic [1:0] awburst,arburst,
  input logic awlock,arlock,awvalid,wvalid,wlast,bready,arvalid,rready,
  output logic awready,wready,arready,bvalid,rvalid,rlast,
  output logic [3:0] bid,rid,output logic [31:0] rdata, output logic [1:0] bresp,rresp
);
  timeunit 1ns; timeprecision 1ps;
  import axi_responder_pkg::*;
  mailbox #(packet) requests=new();
  mailbox #(packet) replies=new();
  bit blocking_reply=0;
  bit running=0;
  int unsigned reset_epoch=0;
  task automatic next_reply(output packet p);
    if(blocking_reply) replies.get(p);
    else if(!replies.try_get(p)) p=new();
  endtask

  packet awq[$],arq[$],bq[$];
  bit automatic_exclusive=1;
  packet reservation[bit[3:0]];
  function automatic longint unsigned lower_bound(packet a);
    longint unsigned unit_size;
    unit_size=1<<a.meta[2:0];
    if(a.meta[4:3]==2) unit_size*=a.count;
    return a.address/unit_size*unit_size;
  endfunction
  function automatic longint unsigned upper_bound(packet a);
    return lower_bound(a)+((a.meta[4:3]==0?1:a.count)<<a.meta[2:0])-1;
  endfunction
  function automatic void resolve_write(packet a);
    packet previous;
    bit matched;
    matched=0;
    if(a.meta[5] && reservation.exists(a.id[3:0])) begin
      previous=reservation[a.id[3:0]];
      matched=previous.address==a.address && previous.count==a.count && previous.meta==a.meta;
      reservation.delete(a.id[3:0]);
    end
    a.side.push_back(!a.meta[5] || matched);
    if(a.meta[5] && !matched) return;
    if(matched && !a.code) a.code=1;
    for(int j=0;j<16;j++) if(reservation.exists(j)) begin
      previous=reservation[j];
      if(lower_bound(a)<=upper_bound(previous) && lower_bound(previous)<=upper_bound(a))
        reservation.delete(j);
    end
  endfunction
  int unsigned depth=16;
  mailbox #(packet) read_replies=new();
  task automatic accept_aw();
    packet a;
    forever begin
      @(negedge clk); awready=awq.size()<depth;
      @(posedge clk);
      if(awvalid && awready) begin
        a=new(); a.address=awaddr; a.id=awid; a.write=1;
        a.count=int'(awlen)+1; a.meta={awlock,awburst,awsize};
        awq.push_back(a);
      end
    end
  endtask
  task automatic accept_ar();
    packet a;
    forever begin
      @(negedge clk); arready=arq.size()<depth;
      @(posedge clk);
      if(arvalid && arready) begin
        a=new(); a.address=araddr; a.id=arid; a.count=int'(arlen)+1;
        a.meta={arlock,arburst,arsize}; if(automatic_exclusive && arlock) reservation[arid]=a;
        arq.push_back(a); requests.put(a);
      end
    end
  endtask
  task automatic collect_w();
    packet a;
    forever begin
      @(negedge clk); wready=awq.size()!=0 && bq.size()<depth;
      @(posedge clk);
      if(wvalid && wready) begin
        a=awq[0]; a.data.push_back(wdata); a.mask.push_back(wstrb);
        if(wlast || a.data.size()==a.count) begin
          if(!wlast || a.data.size()!=a.count) a.code=2;
          if(automatic_exclusive) resolve_write(a);
          void'(awq.pop_front()); bq.push_back(a); requests.put(a);
        end
      end
    end
  endtask
  task automatic drive_b();
    packet a,p;
    forever begin
      do @(negedge clk); while(!bq.size());
      a=bq.pop_front(); next_reply(p);
      repeat(p.delay_cycles) @(negedge clk);
      bid=a.id; bresp=(p.code>=2)?p.code:(automatic_exclusive?a.code:p.code); bvalid=1;
      do @(posedge clk); while(bready!==1);
      @(negedge clk); bvalid=0;
    end
  endtask
  task automatic drive_r();
    packet a,p;
    forever begin
      do @(negedge clk); while(!arq.size());
      a=arq.pop_front();
      if(blocking_reply) read_replies.get(p);
      else if(!read_replies.try_get(p)) p=new();
      repeat(p.delay_cycles) @(negedge clk);
      for(int i=0;i<a.count;i++) begin
        rid=a.id; rdata=p.word(i); rresp=(automatic_exclusive && a.meta[5] && p.code==0)?1:p.code; rlast=i==a.count-1; rvalid=1;
        do @(posedge clk); while(rready!==1);
        @(negedge clk);
      end
      rvalid=0; rlast=0;
    end
  endtask

  task automatic idle();
    awready=0; wready=0; arready=0; bvalid=0; rvalid=0; rlast=0; bid=0; rid=0; bresp=0; rresp=0; rdata=0; awq.delete(); arq.delete(); bq.delete(); reservation.delete();
  endtask

  task automatic respond();
    packet q,r;
    fork
      accept_aw();
      accept_ar();
      collect_w();
      drive_b();
      drive_r();
    join
  endtask

  task automatic serve();
    if(running) $fatal(1,"Responder already active");
    running=1;
    idle();
    forever begin
      wait(rst_n===1);
      fork
        begin forever respond(); end
        wait(rst_n!==1);
      join_any
      disable fork;
      idle();
      reset_epoch++;
    end
  endtask
endinterface
