// SPDX-License-Identifier: Apache-2.0

package axi_line_pkg;
  timeunit 1ns; timeprecision 1ps;
  typedef enum {INVALID, SHARED_CLEAN, SHARED_DIRTY, UNIQUE_CLEAN, UNIQUE_DIRTY} state_t;
endpackage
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
  typedef axi_line_pkg::state_t state_t;
  localparam state_t INVALID=axi_line_pkg::INVALID,SHARED_CLEAN=axi_line_pkg::SHARED_CLEAN,
    SHARED_DIRTY=axi_line_pkg::SHARED_DIRTY,UNIQUE_CLEAN=axi_line_pkg::UNIQUE_CLEAN,
    UNIQUE_DIRTY=axi_line_pkg::UNIQUE_DIRTY;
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

// Share a directory between snoop responders for the same address domain.
// The fabric routes snoops. Cache clients call acquire on a local fill.
package axi_directory_pkg;
  timeunit 1ns; timeprecision 1ps;
  import axi_responder_pkg::*;
  import axi_line_pkg::*;
  class directory;
    virtual axi_snoop_if nodes[$];
    int unsigned line_bytes;
    function void attach(virtual axi_snoop_if node);
      if(node==null || !node.line_bytes) $fatal(1,"Invalid cache node");
      if(nodes.size() && node.line_bytes!=line_bytes) $fatal(1,"Cache line size mismatch");
      foreach(nodes[i]) if(nodes[i]==node) $fatal(1,"Duplicate cache node");
      line_bytes=node.line_bytes; nodes.push_back(node);
    endfunction
    function void acquire(int unsigned requester,longint unsigned addr,
        bit exclusive,dirty,packet fallback);
      longint unsigned tag;
      packet source;
      if(requester>=nodes.size() || (dirty && !exclusive)) $fatal(1,"Invalid acquisition");
      tag=addr/line_bytes; source=fallback;
      foreach(nodes[i]) begin
        if(nodes[i].state_by_tag.exists(tag) &&
           nodes[i].state_by_tag[tag] inside {UNIQUE_DIRTY,SHARED_DIRTY})
          source=nodes[i].contents[tag];
      end
      if(source==null || source.data.size()!=line_bytes/4) $fatal(1,"Missing directory payload");
      foreach(nodes[i]) if(i!=requester && nodes[i].state_by_tag.exists(tag)) begin
        if(exclusive) begin
          nodes[i].state_by_tag.delete(tag); nodes[i].contents.delete(tag);
        end else if(nodes[i].state_by_tag[tag]==UNIQUE_DIRTY)
          nodes[i].state_by_tag[tag]=SHARED_DIRTY;
        else if(nodes[i].state_by_tag[tag]==UNIQUE_CLEAN)
          nodes[i].state_by_tag[tag]=SHARED_CLEAN;
      end
      if(exclusive) begin
        if(dirty || source!=fallback) nodes[requester].fill(addr,UNIQUE_DIRTY,source);
        else nodes[requester].fill(addr,UNIQUE_CLEAN,source);
      end else if(!nodes[requester].state_by_tag.exists(tag) ||
          !(nodes[requester].state_by_tag[tag] inside {UNIQUE_DIRTY,SHARED_DIRTY}))
        nodes[requester].fill(addr,SHARED_CLEAN,source);
      else nodes[requester].fill(addr,SHARED_DIRTY,source);
    endfunction
  endclass
endpackage

// One outstanding transaction per caller. Issue aligned INCR bursts on a wide bus.
interface axi_wide_if #(parameter int AW=40,DW=128,IW=8)(input logic clk,rst_n);
  timeunit 1ns; timeprecision 1ps;
  localparam int B=DW/8;
  logic [AW-1:0] awaddr,araddr;
  logic [IW-1:0] awid,arid,bid,rid;
  logic [DW-1:0] wdata,rdata;
  logic [B-1:0] wstrb;
  logic [7:0] awlen,arlen;
  logic [2:0] awsize,arsize;
  logic [1:0] awburst,arburst,bresp,rresp;
  logic awvalid,awready,wvalid,wready,wlast,bvalid,bready;
  logic arvalid,arready,rvalid,rready,rlast;
  initial if(AW<12 || AW>64 || DW<8 || DW>1024 || (DW&(DW-1)) || IW<1)
    $fatal(1,"Wide AXI parameters");
  task automatic idle();
    awvalid=0; wvalid=0; bready=0; arvalid=0; rready=0; wlast=0;
  endtask
  task automatic burst(input bit wr,input bit[AW-1:0] addr,input bit[IW-1:0] id,
      inout logic[DW-1:0] words[$],input logic[B-1:0] masks[$],
      input int unsigned timeout,output int status);
    bit done;
    int n;
    n=words.size(); status=1;
    if(!n || n>256 || !timeout || addr%B || addr[11:0]+n*B>4096 ||
       (masks.size() && masks.size()!=n)) return;
    status=0;
    fork begin
      fork
        begin
          @(negedge clk);
          if(wr) begin
            fork
              begin
                awaddr=addr; awid=id; awlen=n-1; awsize=$clog2(B); awburst=1; awvalid=1;
                do @(posedge clk); while(awready!==1);
                @(negedge clk); awvalid=0;
              end
              begin
                foreach(words[i]) begin
                  wvalid=1; wlast=i==n-1; wdata=words[i]; wstrb=masks.size()?masks[i]:'1;
                  do @(posedge clk); while(wready!==1);
                  @(negedge clk);
                end
                wvalid=0; wlast=0;
              end
            join
            bready=1;
            do @(posedge clk); while(bvalid!==1);
            if(bid!==id || bresp!==0) status=2;
          end else begin
            araddr=addr; arid=id; arlen=n-1; arsize=$clog2(B); arburst=1; arvalid=1;
            do @(posedge clk); while(arready!==1);
            @(negedge clk); arvalid=0; rready=1;
            foreach(words[i]) begin
              do @(posedge clk); while(rvalid!==1);
              words[i]=rdata;
              if(rid!==id || rresp!==0 || rlast!==(i==n-1)) status=2;
            end
          end
          @(negedge clk); done=1;
        end
        wait(rst_n!==1);
        repeat(timeout) @(posedge clk);
      join_any
      disable fork;
    end join
    if(!done) status=rst_n===1?3:4;
    idle();
  endtask

  typedef struct {
    bit write_en;
    bit [AW-1:0] address;
    bit [IW-1:0] id;
    bit [1:0] kind;
    bit [2:0] size;
    logic [DW-1:0] beats[$];
    logic [B-1:0] strobes[$];
    logic [1:0] responses[$];
  } operation_t;
  function automatic bit legal_operation(input operation_t op);
    int n,bytes,first,span;
    logic [B-1:0] mask;
    n=op.beats.size(); bytes=1<<op.size;
    if(!n || n>256 || op.kind==3 || bytes>B ||
       (op.strobes.size() && op.strobes.size()!=n)) return 0;
    if(!op.kind && n>16) return 0;
    if(op.kind==2 && (!(n inside {2,4,8,16}) || op.address%bytes)) return 0;
    first=op.address[11:0]; span=(op.kind==0?1:n)*bytes;
    if(op.kind==1 && first-first%bytes+span>4096) return 0;
    if(op.write_en) foreach(op.beats[j]) begin
      mask=operation_lanes(op,j);
      if(op.strobes.size() && (op.strobes[j]&~mask)!==0) return 0;
    end
    return 1;
  endfunction
  function automatic logic [B-1:0] operation_lanes(input operation_t op,input int j);
    int bytes,offset,aligned,span,start_lane;
    logic [B-1:0] lanes;
    bytes=1<<op.size; offset=op.address[11:0]; aligned=offset-offset%bytes;
    span=bytes*op.beats.size();
    if(op.kind==1 && j) offset=aligned+j*bytes;
    if(op.kind==2) offset=aligned-aligned%span+(aligned+j*bytes)%span;
    start_lane=offset%B; lanes='0;
    for(int k=start_lane;k<start_lane+bytes-offset%bytes;k++) lanes[k]=1;
    return lanes;
  endfunction
  // Each accepted address owns one response queue entry. W follows AW order.
  task automatic issue_window(inout operation_t ops[$],input int unsigned timeout,
                              output int status);
    typedef int indices_t[$];
    indices_t read_ids[bit[IW-1:0]],write_ids[bit[IW-1:0]];
    int nr,nw;
    bit done,fault;
    status=1; nr=0; nw=0;
    if(!timeout || !ops.size()) return;
    foreach(ops[i]) begin
      if(!legal_operation(ops[i])) return;
      if(ops[i].write_en) nw++; else nr++;
    end
    foreach(ops[i]) ops[i].responses.delete();
    status=0;
    fork begin
      fork
        begin
          @(negedge clk);
          fork
            begin
              foreach(ops[i]) if(ops[i].write_en) begin
                awaddr=ops[i].address; awid=ops[i].id; awsize=ops[i].size;
                awlen=ops[i].beats.size()-1; awburst=ops[i].kind; awvalid=1;
                do @(posedge clk); while(awready!==1);
                if(!write_ids.exists(awid)) write_ids[awid]={};
                write_ids[awid].push_back(i);
                @(negedge clk); awvalid=0;
              end
            end
            begin
              foreach(ops[i]) if(ops[i].write_en) begin
                for(int j=0;j<ops[i].beats.size();j++) begin
                  wvalid=1; wdata=ops[i].beats[j]; wlast=j+1==ops[i].beats.size();
                  wstrb=ops[i].strobes.size()?ops[i].strobes[j]:operation_lanes(ops[i],j);
                  do @(posedge clk); while(wready!==1);
                  @(negedge clk);
                end
                wvalid=0; wlast=0;
              end
            end
            begin
              bready=nw!=0;
              repeat(nw) begin
                int index;
                do @(posedge clk); while(bvalid!==1);
                if($isunknown(bid) || !write_ids.exists(bid) || !write_ids[bid].size()) begin
                  fault=1; break;
                end
                index=write_ids[bid].pop_front();
                ops[index].responses.push_back(bresp);
                if(bresp!==0) status=2;
              end
              @(negedge clk); bready=0;
            end
            begin
              foreach(ops[i]) if(!ops[i].write_en) begin
                arid=ops[i].id; araddr=ops[i].address; arsize=ops[i].size;
                arburst=ops[i].kind; arlen=ops[i].beats.size()-1; arvalid=1;
                do @(posedge clk); while(arready!==1);
                if(!read_ids.exists(arid)) read_ids[arid]={};
                read_ids[arid].push_back(i);
                @(negedge clk); arvalid=0;
              end
            end
            begin
              rready=nr!=0;
              while(nr) begin
                int index,j;
                do @(posedge clk); while(rvalid!==1);
                if($isunknown(rid) || !read_ids.exists(rid) || !read_ids[rid].size()) begin
                  fault=1; break;
                end
                index=read_ids[rid][0]; j=ops[index].responses.size();
                ops[index].beats[j]=rdata; ops[index].responses.push_back(rresp);
                if(rresp!==0) status=2;
                if(rlast!==(j+1==ops[index].beats.size())) begin fault=1; break; end
                if(rlast) begin void'(read_ids[rid].pop_front()); nr--; end
              end
              @(negedge clk); rready=0;
            end
          join
          done=1;
        end
        wait(fault || rst_n!==1);
        repeat(timeout) @(posedge clk);
      join_any
      disable fork;
    end join
    if(fault) status=5;
    else if(!done) status=rst_n===1?3:4;
    idle();
  endtask
endinterface
