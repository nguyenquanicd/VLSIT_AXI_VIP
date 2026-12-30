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
// Opt-in snoop reply policy. Tags are scoped to one local snoop port.
  typedef enum {INVALID, SHARED_CLEAN, SHARED_DIRTY, UNIQUE_CLEAN, UNIQUE_DIRTY} state_t;
  state_t state_by_tag[longint unsigned];
  packet contents[longint unsigned];
  int unsigned line_bytes=64;
  function automatic void fill(input longint unsigned address,input state_t state,input packet payload);
    longint unsigned tag;
    packet copy;
    if(!line_bytes || line_bytes%4 || line_bytes&(line_bytes-1) ||
       payload.data.size()!=line_bytes/4) $fatal(1,"Cache line configuration");
    tag=address/line_bytes; copy=new(); copy.data=payload.data;
    contents[tag]=copy; state_by_tag[tag]=state;
  endfunction
  task automatic snoop_policy();
    packet q,r;
    longint unsigned tag;
    bit unique_before,dirty,send_data,invalidate,pass_dirty;
    int op;
    forever begin
      requests.get(q); r=new(); tag=q.address/line_bytes; op=q.meta[3:0];
      if(state_by_tag.exists(tag) && state_by_tag[tag]!=INVALID) begin
        unique_before=state_by_tag[tag] inside {UNIQUE_CLEAN,UNIQUE_DIRTY};
        dirty=state_by_tag[tag] inside {SHARED_DIRTY,UNIQUE_DIRTY};
        invalidate=op inside {7,9,13};
        send_data=(op inside {0,1,2,3,7}) || (dirty && (op inside {8,9}));
        pass_dirty=dirty && (op inside {1,7,8,9});
        if(!(op inside {0,1,2,3,7,8,9,13})) begin
          r.code=2;
        end else begin
          if(send_data) r.data=contents[tag].data;
          r.code={unique_before,!invalidate,pass_dirty,1'b0,send_data};
          if(invalidate) begin contents.delete(tag); state_by_tag.delete(tag); end
          else state_by_tag[tag]=dirty && !pass_dirty?SHARED_DIRTY:SHARED_CLEAN;
        end
      end
      replies.put(r);
    end
  endtask
endinterface
