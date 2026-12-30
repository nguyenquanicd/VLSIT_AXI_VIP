// SPDX-License-Identifier: Apache-2.0

// Separate ACE-style snoop channel. Attach only to a coherent integration.
interface axi_snoop_if(input logic clk,rst_n,acvalid,crready,cdready,
    input logic [31:0] acaddr,input logic [3:0] acsnoop,input logic [2:0] acprot);
  timeunit 1ns; timeprecision 1ps;
  logic acready=0,crvalid=0,cdvalid=0,cdlast;
  logic [4:0] crresp;
  logic [31:0] cddata;
  import axi_responder_pkg::*;
  mailbox #(packet) requests=new(),replies=new();
  task automatic serve();
    forever begin
      wait(rst_n===1);
      fork
        forever begin
          packet q,r;
          @(negedge clk); acready=1;
          do @(posedge clk); while(acvalid!==1);
          q=new(); q.address=acaddr; q.meta={acprot,acsnoop}; requests.put(q);
          @(negedge clk); acready=0; replies.get(r);
          @(negedge clk); crresp={r.code[4:1],r.data.size()!=0}; crvalid=1;
          do @(posedge clk); while(crready!==1);
          @(negedge clk); crvalid=0;
          foreach(r.data[i]) begin
            cddata=r.data[i]; cdlast=i+1==r.data.size(); cdvalid=1;
            do @(posedge clk); while(cdready!==1);
            @(negedge clk); cdvalid=0;
          end
        end
        wait(rst_n!==1);
      join_any
      disable fork;
      acready=0; crvalid=0; cdvalid=0;
    end
  endtask
endinterface
