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
package axi_bus_types_pkg;
  timeunit 1ns; timeprecision 1ps;
  class geometry #(int AW=40,DW=128,IW=8,AWUW=0,WUW=0,BUW=0,ARUW=0,RUW=0);
    localparam int B=DW/8;
    typedef struct {
      bit write_en;
      bit [AW-1:0] address;
      bit [IW-1:0] id;
      bit [1:0] kind;
      bit [2:0] size;
      logic [DW-1:0] beats[$];
      logic [B-1:0] strobes[$];
      logic [1:0] responses[$];
      logic [(AWUW>0?AWUW:1)-1:0] aw_user='0;
      logic [(WUW>0?WUW:1)-1:0] w_user[$];
      logic [(BUW>0?BUW:1)-1:0] b_user='0;
      logic [(ARUW>0?ARUW:1)-1:0] ar_user='0;
      logic [(RUW>0?RUW:1)-1:0] r_user[$];
    } operation_t;
    typedef struct {
      int unsigned address_gap;
      int unsigned w_gaps[$];
    } launch_timing_t;
    typedef struct packed {
      int unsigned predecessor,successor;
    } dependency_t;
    static function logic [B-1:0] operation_lanes(const ref operation_t op,input int j);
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
    static function bit legal_operation(const ref operation_t op);
      int n,bytes,first,span;
      logic [B-1:0] mask;
      n=op.beats.size(); bytes=1<<op.size;
      if(!n || n>256 || op.kind==3 || bytes>B ||
         (op.strobes.size() && op.strobes.size()!=n)) return 0;
      if(op.w_user.size() && (!op.write_en || !WUW || op.w_user.size()!=n)) return 0;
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
    typedef struct {
      longint unsigned ticket;
      operation_t op;
      logic [2:0] prot;
      logic [3:0] cache,qos,region;
      bit exclusive;
      bit malformed;
      bit managed_exclusive,write_permitted;
      bit exclusive_unsupported;
    } request_t;
    typedef struct {
      longint unsigned ticket;
      logic [DW-1:0] data[$];
      logic [1:0] codes[$];
      int unsigned delay_cycles;
      logic [(BUW>0?BUW:1)-1:0] b_user='0;
      logic [(RUW>0?RUW:1)-1:0] r_user[$];
      // Idle opportunities after each accepted non-final R beat.
      int unsigned r_gaps[$];
    } reply_t;

    typedef struct packed {
      bit [2:0] prot;
      bit [3:0] cache,qos,region;
      bit exclusive;
    } attributes_t;
  endclass
endpackage

interface axi_wide_if #(parameter int AW=40,DW=128,IW=8,AWUW=0,WUW=0,BUW=0,ARUW=0,RUW=0)(input logic clk,rst_n);
  timeunit 1ns; timeprecision 1ps;
  localparam int B=DW/8;
  typedef axi_bus_types_pkg::geometry #(AW,DW,IW,AWUW,WUW,BUW,ARUW,RUW) types_t;
  logic [AW-1:0] awaddr,araddr;
  logic [IW-1:0] awid,arid,bid,rid;
  logic [DW-1:0] wdata,rdata;
  logic [B-1:0] wstrb;
  logic [7:0] awlen,arlen;
  logic [2:0] awsize,arsize;
  logic [1:0] awburst,arburst,bresp,rresp;
  logic awvalid,awready,wvalid,wready,wlast,bvalid,bready;
  logic arvalid,arready,rvalid,rready,rlast;
  logic [3:0] awcache,arcache,awqos,arqos,awregion,arregion;
  logic [2:0] awprot,arprot;
  logic awlock,arlock;
  logic [(AWUW>0?AWUW:1)-1:0] awuser;
  logic [(WUW>0?WUW:1)-1:0] wuser;
  logic [(BUW>0?BUW:1)-1:0] buser;
  logic [(ARUW>0?ARUW:1)-1:0] aruser;
  logic [(RUW>0?RUW:1)-1:0] ruser;
  clocking passive @(posedge clk);
    default input #1step;
    input awuser,wuser,buser,aruser,ruser;
    input rst_n,awaddr,araddr,awid,arid,bid,rid,wdata,rdata,wstrb,awlen,arlen;
    input awsize,arsize,awburst,arburst,bresp,rresp;
    input awvalid,awready,wvalid,wready,wlast,bvalid,bready;
    input arvalid,arready,rvalid,rready,rlast;
    input awcache,arcache,awqos,arqos,awregion,arregion,awprot,arprot,awlock,arlock;
  endclocking
  initial if(AW<12 || AW>64 || DW<8 || DW>1024 || (DW&(DW-1)) || IW<1 ||
              AWUW<0 || WUW<0 || BUW<0 || ARUW<0 || RUW<0)
    $fatal(1,"Wide AXI parameters");
  task automatic idle();
    awvalid=0; wvalid=0; bready=0; arvalid=0; rready=0; wlast=0;
    awcache=0; arcache=0; awqos=0; arqos=0; awregion=0; arregion=0;
    awuser=0; aruser=0; wuser=0;
    awprot=0; arprot=0; awlock=0; arlock=0;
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
          awuser=0; aruser=0; wuser=0;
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

  typedef types_t::operation_t operation_t;
  function automatic bit legal_operation(input operation_t op);
    return types_t::legal_operation(op);
  endfunction
  function automatic logic [B-1:0] operation_lanes(input operation_t op,input int j);
    return types_t::operation_lanes(op,j);
  endfunction
  // Each accepted address owns one response queue entry. W follows AW order.
  typedef types_t::attributes_t attributes_t;
  function automatic bit legal_exclusive(input operation_t op);
    int span;
    span=op.beats.size()*(1<<op.size);
    return op.beats.size() inside {1,2,4,8,16} && span<=128 && op.address%span==0;
  endfunction
  // Configure before launching the window. Both the UVM and pin APIs use it.
  bit order_overlaps=0;
  typedef struct packed {bit [AW-1:0] low,high;} extent_t;
  function automatic extent_t extent(input operation_t op);
    int unsigned width,span;
    extent_t r;
    width=1<<op.size;
    span=width*(op.kind==0?1:op.beats.size());
    r.low=op.address;
    if(op.kind==2) r.low-=op.address%span;
    r.high=r.low-r.low%width+span-1;
    return r;
  endfunction
  // Sampled independently at the start of each wide window.
  bit rready_pattern[$],bready_pattern[$];
  typedef types_t::launch_timing_t launch_timing_t;
  typedef types_t::dependency_t dependency_t;
  int unsigned skipped_operations[$];

  function automatic bit dependency_failed(const ref int required_indices[$],
      const ref bit failed[]);
    foreach(required_indices[k]) if(failed[required_indices[k]]) return 1;
    return 0;
  endfunction
  task automatic issue_window(inout operation_t ops[$],input int unsigned timeout,
                              output int status,input dependency_t dependencies[$]={},
                              input dependency_t success_dependencies[$]={});
    attributes_t defaults[$];
    issue_window_with_attributes(ops,defaults,timeout,status,{},dependencies,success_dependencies);
  endtask
  task automatic issue_window_with_attributes(inout operation_t ops[$],
      input attributes_t attributes[$],input int unsigned timeout,output int status,
      input launch_timing_t timing[$]={},input dependency_t dependencies[$]={},
      input dependency_t success_dependencies[$]={});
    typedef int indices_t[$];
    indices_t read_ids[bit[IW-1:0]],write_ids[bit[IW-1:0]];
    indices_t predecessors[],required_ok[];
    extent_t spans[];
    bit retired[],write_data_done[],failed[],cancelled[];
    int nr,nw;
    bit rp[$],bp[$],can_r,can_b;
    bit done,fault;
    skipped_operations.delete();
    status=1; nr=0; nw=0;
    if(!timeout || !ops.size() || timing.size()>ops.size() ||
       (attributes.size() && attributes.size()!=ops.size())) return;
    if(!attributes.size()) repeat(ops.size()) attributes.push_back('0);
    foreach(ops[i]) begin
      if(!legal_operation(ops[i])) return;
      if(attributes[i].exclusive && !legal_exclusive(ops[i])) return;
      if(ops[i].write_en) nw++; else nr++;
    end
    foreach(timing[i]) begin
      if($isunknown(timing[i].address_gap)) return;
      if(timing[i].w_gaps.size() && (!ops[i].write_en ||
         timing[i].w_gaps.size()!=ops[i].beats.size())) return;
      for(int j=0;j<timing[i].w_gaps.size();j++)
        if($isunknown(timing[i].w_gaps[j])) return;
    end
    rp=rready_pattern; bp=bready_pattern;
    foreach(rp[k]) can_r|=rp[k];
    foreach(bp[k]) can_b|=bp[k];
    if((nr && rp.size() && !can_r) || (nw && bp.size() && !can_b)) return;
    predecessors=new[ops.size()];
    required_ok=new[ops.size()];
    retired=new[ops.size()];
    write_data_done=new[ops.size()];
    failed=new[ops.size()];
    cancelled=new[ops.size()];
    if(order_overlaps) begin
      spans=new[ops.size()];
      foreach(ops[i]) begin
        spans[i]=extent(ops[i]);
        for(int j=0;j<i;j++) begin
          if(!(ops[i].write_en || ops[j].write_en)) continue;
          if(spans[i].low<=spans[j].high && spans[j].low<=spans[i].high)
            predecessors[i].push_back(j);
        end
      end
    end
    foreach(dependencies[k]) begin
      dependency_t link_spec;
      link_spec=dependencies[k];
      if($isunknown(link_spec) || link_spec.predecessor>=link_spec.successor ||
         link_spec.successor>=ops.size()) return;
      predecessors[link_spec.successor].push_back(link_spec.predecessor);
    end
    foreach(success_dependencies[k]) begin
      dependency_t link_spec;
      link_spec=success_dependencies[k];
      if($isunknown(link_spec) || link_spec.predecessor>=link_spec.successor ||
         link_spec.successor>=ops.size()) return;
      predecessors[link_spec.successor].push_back(link_spec.predecessor);
      required_ok[link_spec.successor].push_back(link_spec.predecessor);
    end
    foreach(ops[i]) begin
      ops[i].responses.delete(); ops[i].r_user.delete(); ops[i].b_user='0;
    end
    status=0;
    fork begin
      fork
        begin
          @(negedge clk);
          fork
            begin
              foreach(ops[i]) if(ops[i].write_en) begin
                for(int k=0;k<predecessors[i].size();k++)
                  while(!retired[predecessors[i][k]]) @(negedge clk);
                if(dependency_failed(required_ok[i],failed)) begin
                  failed[i]=1; cancelled[i]=1; retired[i]=1; nw--; status=2;
                  continue;
                end
                if(i<timing.size()) repeat(timing[i].address_gap) @(negedge clk);
                awaddr=ops[i].address; awid=ops[i].id; awsize=ops[i].size;
                awlen=ops[i].beats.size()-1; awburst=ops[i].kind;
                {awprot,awcache,awqos,awregion,awlock}=attributes[i];
                awuser=AWUW?ops[i].aw_user:'0;
                awvalid=1;
                do @(posedge clk); while(awready!==1);
                @(negedge clk);
                if(!write_ids.exists(awid)) write_ids[awid]={};
                write_ids[awid].push_back(i);
                awvalid=0;
              end
            end
            begin
              foreach(ops[i]) if(ops[i].write_en) begin
                for(int k=0;k<predecessors[i].size();k++)
                  while(!retired[predecessors[i][k]]) @(negedge clk);
                if(dependency_failed(required_ok[i],failed)) continue;
                for(int j=0;j<ops[i].beats.size();j++) begin
                  if(i<timing.size() && timing[i].w_gaps.size())
                    repeat(timing[i].w_gaps[j]) @(negedge clk);
                  wuser=(WUW && ops[i].w_user.size())?ops[i].w_user[j]:'0;
                  wvalid=1; wdata=ops[i].beats[j]; wlast=j+1==ops[i].beats.size();
                  wstrb=ops[i].strobes.size()?ops[i].strobes[j]:operation_lanes(ops[i],j);
                  do @(posedge clk); while(wready!==1);
                  @(negedge clk);
                  wvalid=0; wlast=0;
                  if(j+1==ops[i].beats.size()) write_data_done[i]=1;
                end
                wvalid=0; wlast=0;
              end
            end
            begin
              int phase_b;
              phase_b=0;
              while(nw) begin
                int index;
                bready=bp.size()?bp[phase_b]:1;
                if(bp.size()) phase_b=(phase_b+1)%bp.size();
                @(posedge clk);
                if(!bready || bvalid!==1) begin @(negedge clk); continue; end
                if($isunknown(bid) || !write_ids.exists(bid) || !write_ids[bid].size()) begin
                  fault=1; break;
                end
                index=write_ids[bid][0];
                if(!write_data_done[index]) begin fault=1; break; end
                void'(write_ids[bid].pop_front());
                ops[index].b_user=BUW?buser:'0;
                ops[index].responses.push_back(bresp);
                failed[index]=bresp!==(attributes[index].exclusive?2'b01:2'b00);
                retired[index]=1;
                if(bresp!==0 && !(attributes[index].exclusive && bresp===1)) status=2;
                nw--;
                @(negedge clk);
              end
              bready=0;
            end
            begin
              foreach(ops[i]) if(!ops[i].write_en) begin
                for(int k=0;k<predecessors[i].size();k++)
                  while(!retired[predecessors[i][k]]) @(negedge clk);
                if(dependency_failed(required_ok[i],failed)) begin
                  failed[i]=1; cancelled[i]=1; retired[i]=1; nr--; status=2;
                  continue;
                end
                if(i<timing.size()) repeat(timing[i].address_gap) @(negedge clk);
                arid=ops[i].id; araddr=ops[i].address; arsize=ops[i].size;
                arburst=ops[i].kind; arlen=ops[i].beats.size()-1;
                {arprot,arcache,arqos,arregion,arlock}=attributes[i];
                aruser=ARUW?ops[i].ar_user:'0;
                arvalid=1;
                do @(posedge clk); while(arready!==1);
                @(negedge clk);
                if(!read_ids.exists(arid)) read_ids[arid]={};
                read_ids[arid].push_back(i);
                arvalid=0;
              end
            end
            begin
              int phase_r;
              phase_r=0;
              while(nr) begin
                int index,j;
                rready=rp.size()?rp[phase_r]:1;
                if(rp.size()) phase_r=(phase_r+1)%rp.size();
                @(posedge clk);
                if(!rready || rvalid!==1) begin @(negedge clk); continue; end
                if($isunknown(rid) || !read_ids.exists(rid) || !read_ids[rid].size()) begin
                  fault=1; break;
                end
                index=read_ids[rid][0]; j=ops[index].responses.size();
                if(j>=ops[index].beats.size()) begin fault=1; break; end
                if(rlast!==(j+1==ops[index].beats.size())) begin fault=1; break; end
                if(RUW) ops[index].r_user.push_back(ruser);
                ops[index].beats[j]=rdata; ops[index].responses.push_back(rresp);
                if(rresp!==(attributes[index].exclusive?2'b01:2'b00)) failed[index]=1;
                if(rresp!==0 && !(attributes[index].exclusive && rresp===1)) status=2;
                if(rlast) begin
                  void'(read_ids[rid].pop_front()); nr--; retired[index]=1;
                end
                @(negedge clk);
              end
              rready=0;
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
    foreach(cancelled[i]) if(cancelled[i]) skipped_operations.push_back(i);
    idle();
  endtask

  // Target side. The caller provides response contents, never a reference DUT.
  typedef types_t::request_t request_t;
  typedef types_t::reply_t reply_t;
  typedef struct packed {logic [DW-1:0] data; logic [B-1:0] mask; logic last; logic [(WUW>0?WUW:1)-1:0] user_bits;} write_beat_t;
  mailbox #(request_t) captured=new();
  mailbox #(reply_t) pending=new();
  int unsigned max_outstanding=32,max_buffered_w=512;
  bit stall_aw,stall_ar,stall_w,allow_interleave=1;
  bit automatic_exclusive=0;
  int exclusive_granule_bytes=0;
  bit prioritize_qos=0;
  int unsigned qos_age_limit=16;
  typedef bit [IW-1:0] source_id_t;
  function automatic bit same_reservation(input request_t rd,wr);
    return rd.op.address==wr.op.address && rd.op.kind==wr.op.kind &&
           rd.op.size==wr.op.size && rd.op.beats.size()==wr.op.beats.size() &&
           rd.prot===wr.prot && rd.cache===wr.cache && rd.region===wr.region;
  endfunction
  function automatic bit [AW-1:0] beat_word(input operation_t op,input int j);
    int width,span,offset,aligned;
    bit [AW-1:0] base;
    width=1<<op.size; span=width*op.beats.size();
    aligned=op.address[11:0]-op.address[11:0]%width;
    offset=aligned;
    if(op.kind==1) offset+=j*width;
    if(op.kind==2) offset=aligned-aligned%span+(aligned+j*width)%span;
    base=op.address; base[11:0]=offset-offset%B;
    return base;
  endfunction

  // Only strobed bytes can invalidate a monitor. Carry the page base at
  // full address width, even for a 64-bit address at the end of memory.
  function automatic extent_t reservation_extent(input operation_t rd,
      input int unsigned granule);
    extent_t area;
    int unsigned span;
    bit [AW-1:0] mask;
    area=extent(rd);
    if(granule==0) return area;
    span=rd.beats.size() << rd.size;
    if(span>granule) granule=span;
    mask=AW'(granule-1);
    area.low &= ~mask;
    area.high |= mask;
    return area;
  endfunction

  function automatic bit touches(input operation_t wr,input extent_t area);
    extent_t written;
    bit [AW-1:0] word_base,byte_address;
    written=extent(wr);
    if(area.high<written.low || written.high<area.low) return 0;
    foreach(wr.beats[j]) begin
      word_base=beat_word(wr,j);
      for(int lane=0;lane<B;lane++) if(wr.strobes[j][lane]) begin
        byte_address=word_base+lane;
        if(byte_address>=area.low && byte_address<=area.high) return 1;
      end
    end
    return 0;
  endfunction
  function automatic logic [1:0] resolve_code(input request_t req,input logic [1:0] code);
    if(req.malformed) return 2'b10;
    if(!req.managed_exclusive || !req.exclusive || $isunknown(code) || code[1]) return code;
    if(req.exclusive_unsupported) return 2'b00;
    return (!req.op.write_en || req.write_permitted)?2'b01:2'b00;
  endfunction
  longint unsigned next_ticket=1,discarded_replies=0;
  bit target_running;
  function automatic request_t sample_address(bit wr);
    request_t q;
    q.ticket=next_ticket++;
    q.op.aw_user=(wr && AWUW)?awuser:'0;
    q.op.ar_user=(!wr && ARUW)?aruser:'0;
    q.op.write_en=wr;
    q.op.address=wr?awaddr:araddr; q.op.id=wr?awid:arid;
    q.op.size=wr?awsize:arsize; q.op.kind=wr?awburst:arburst;
    q.prot=wr?awprot:arprot; q.cache=wr?awcache:arcache;
    q.qos=wr?awqos:arqos; q.region=wr?awregion:arregion;
    q.exclusive=wr?awlock:arlock;
    q.malformed=wr?$isunknown({awaddr,awid,awsize,awlen,awburst}):
                   $isunknown({araddr,arid,arsize,arlen,arburst});
    repeat($isunknown(wr?awlen:arlen)?1:1+int'(wr?awlen:arlen)) q.op.beats.push_back('x);
    q.malformed|=!legal_operation(q.op) || $isunknown(wr?awlock:arlock) ||
                 (q.exclusive && !legal_exclusive(q.op));
    return q;
  endfunction
  task automatic target_idle();
    awready=0; arready=0; wready=0; bvalid=0; rvalid=0; rlast=0;
    buser=0; ruser=0;
    bresp=0; rresp=0; bid=0; rid=0; rdata=0;
  endtask
  // Optional responder storage. The external mailbox policy remains the default.
  typedef bit [AW-1:0] sparse_addr_t;
  typedef struct {
    sparse_addr_t low,high;
    bit readable,writable;
    int unsigned latency,gap;
    bit external_reply,supports_exclusive;
  } sparse_region_t;
  sparse_region_t sparse_regions[$];
  logic [7:0] sparse_bytes[sparse_addr_t];
  logic [7:0] sparse_fill='0;
  logic [(BUW>0?BUW:1)-1:0] sparse_buser='0;
  logic [(RUW>0?RUW:1)-1:0] sparse_ruser='0;
  bit sparse_mode=0,sparse_clear_on_reset=0;
  longint unsigned sparse_committed=0,sparse_failed_exclusive=0,sparse_errors=0;

  typedef struct {
    sparse_addr_t low,high;
    bit wr;
    logic [1:0] code;
    int beat;
    longint unsigned skip,limit,hits;
  } sparse_fault_t;
  sparse_fault_t sparse_faults[$];
  longint unsigned sparse_bad_read_beats=0;

  function automatic void add_sparse_fault(input sparse_addr_t low,high,
      input bit wr,input logic [1:0] code,input int beat=-1,
      input longint unsigned skip=0,limit=0);
    sparse_fault_t rule;
    if(target_running || low>high || !(code inside {2'b10,2'b11}) ||
       $isunknown(code) || beat< -1 || beat>255)
      $fatal(1,"Invalid or late AXI sparse fault");
    rule='{low,high,wr,code,beat,skip,limit,0};
    sparse_faults.push_back(rule);
  endfunction

  // Match at snapshot or write assembly. Backpressure cannot consume a rule.
  function automatic logic [1:0] sparse_beat_fault(input request_t q,input int j);
    sparse_addr_t base;
    logic [B-1:0] lanes;
    if(!sparse_faults.size()) return 0;
    base=beat_word(q.op,j);
    if(q.op.write_en) lanes=q.op.strobes[j];
    else lanes=operation_lanes(q.op,j);
    foreach(sparse_faults[i]) begin
      bit hit;
      hit=0;
      if(sparse_faults[i].wr!=q.op.write_en ||
         (sparse_faults[i].beat>=0 && sparse_faults[i].beat!=j) ||
         (sparse_faults[i].limit && sparse_faults[i].hits>=sparse_faults[i].limit)) continue;
      for(int k=0;k<B;k++) if(lanes[k]) begin
        sparse_addr_t addr;
        addr=base+k;
        if(addr>=sparse_faults[i].low && addr<=sparse_faults[i].high) begin
          hit=1; break;
        end
      end
      if(!hit) continue;
      if(sparse_faults[i].skip) begin sparse_faults[i].skip--; continue; end
      sparse_faults[i].hits++;
      return sparse_faults[i].code;
    end
    return 0;
  endfunction

  function automatic void add_sparse_region(input sparse_addr_t low,high,
      input bit readable,writable,input int unsigned latency=0,gap=0,
      input bit external_reply=0,supports_exclusive=1);
    sparse_region_t region;
    if(target_running || low>high) $fatal(1,"Invalid or late AXI sparse region");
    foreach(sparse_regions[i])
      if(low<=sparse_regions[i].high && high>=sparse_regions[i].low)
        $fatal(1,"Overlapping AXI sparse regions");
    region='{low,high,readable,writable,latency,gap,external_reply,supports_exclusive};
    sparse_regions.push_back(region);
  endfunction

  function automatic void add_external_region(input sparse_addr_t low,high,
      input bit readable=1,writable=1,supports_exclusive=1);
    add_sparse_region(low,high,readable,writable,0,0,1,supports_exclusive);
  endfunction

  function automatic logic [1:0] sparse_decode(input request_t q,output sparse_region_t region);
    extent_t area;
    region='{default:0};
    region.supports_exclusive=1;
    if(q.malformed) return 2'b10;
    area=extent(q.op);
    if(!sparse_regions.size()) return 2'b00;
    foreach(sparse_regions[i]) begin
      if(area.low<sparse_regions[i].low || area.high>sparse_regions[i].high) continue;
      region=sparse_regions[i];
      if(q.op.write_en ? !region.writable : !region.readable) return 2'b10;
      return 2'b00;
    end
    return 2'b11;
  endfunction

  function automatic reply_t sparse_response(input request_t q,input sparse_region_t region,
                                             input logic [1:0] code);
    reply_t r;
    sparse_addr_t base,addr;
    logic [DW-1:0] word_value;
    logic [B-1:0] lanes;
    r.ticket=q.ticket; r.delay_cycles=region.latency;
    if(q.op.write_en) begin
      if(code[1]) sparse_errors++;
      r.codes.push_back(code); r.b_user=sparse_buser;
      if(!code[1] && q.write_permitted) begin
        foreach(q.op.beats[j]) begin
          base=beat_word(q.op,j);
          for(int k=0;k<B;k++) if(q.op.strobes[j][k]) begin
            addr=base+k;
            sparse_bytes[addr]=q.op.beats[j][8*k+:8];
          end
        end
        sparse_committed++;
      end else if(!code[1] && q.exclusive) sparse_failed_exclusive++;
    end else begin
      bit failed;
      failed=0;
      foreach(q.op.beats[j]) begin
        logic [1:0] beat_code;
        beat_code=code;
        if(!code[1]) beat_code=sparse_beat_fault(q,j);
        if(beat_code[1]) begin
          failed=1; sparse_bad_read_beats++;
        end
        word_value='0;
        if(!beat_code[1]) begin
          base=beat_word(q.op,j); lanes=operation_lanes(q.op,j);
          for(int k=0;k<B;k++) if(lanes[k]) begin
            addr=base+k;
            word_value[8*k+:8]=sparse_bytes.exists(addr)?sparse_bytes[addr]:sparse_fill;
          end
        end
        r.codes.push_back(beat_code); r.data.push_back(word_value); r.r_user.push_back(sparse_ruser);
        if(j+1<q.op.beats.size()) r.r_gaps.push_back(region.gap);
      end
      if(failed) sparse_errors++;
    end
    return r;
  endfunction

  task automatic target_epoch();
    typedef longint unsigned tag_t;
    typedef tag_t fifo_t[$];
    fifo_t aw_fifo,order_r[bit[IW-1:0]],order_b[bit[IW-1:0]],scheduled;
    request_t transactions[tag_t],q;
    request_t reservations[source_id_t];
    bit armed[source_id_t];
    bit manage,local_store;
    logic [1:0] local_code;
    sparse_region_t local_region;
    source_id_t invalidate_ids[$];
    reply_t replies[tag_t],response;
    write_beat_t w_fifo[$],beat_in;
    int progress[tag_t];
    int unsigned age[tag_t];
    int pick[2],score[2];
    bit external_tickets[tag_t];
    tag_t active_b,active_r,hold_read,t;
    int nr,nw;
    bit take_aw,take_ar,take_w,take_b,take_r;
    int unsigned granule;
    if(!axi_responder_pkg::valid_exclusive_granule(exclusive_granule_bytes))
      $fatal(1,"exclusive_granule_bytes must be zero or a power of two through 128");
    granule=exclusive_granule_bytes;
    nr=0; nw=0; local_store=sparse_mode; manage=automatic_exclusive || local_store;
    forever begin
      @(negedge clk);
      awready=!stall_aw && nw<max_outstanding;
      arready=!stall_ar && nr<max_outstanding;
      wready=!stall_w && w_fifo.size()<max_buffered_w;
      while(pending.try_get(response)) begin
        t=response.ticket;
        if(!external_tickets.exists(t) || replies.exists(t)) begin discarded_replies++; continue; end
        replies[t]=response; age[t]=0; scheduled.push_back(t);
      end
      // Rank only eligible ID heads. A stalled output never re-arbitrates.
      foreach(pick[ch]) begin pick[ch]=-1; score[ch]=-1; end
      foreach(scheduled[j]) begin
        int ch,rank_value;
        t=scheduled[j]; q=transactions[t]; ch=q.op.write_en;
        if(replies[t].delay_cycles) begin replies[t].delay_cycles--; continue; end
        if(ch) begin
          if(bvalid || order_b[q.op.id][0]!=t) continue;
        end else if(rvalid || order_r[q.op.id][0]!=t || (hold_read && hold_read!=t)) continue;
        rank_value=0;
        if(prioritize_qos) begin
          if(!$isunknown(q.qos)) rank_value=q.qos;
          if(qos_age_limit && age[t]>=qos_age_limit) rank_value=16;
          if(age[t]!='1) age[t]++;
        end
        if(rank_value>score[ch]) begin
          score[ch]=rank_value; pick[ch]=j;
        end
      end
      // Delete in descending index order so both picks refer to the same scan.
      for(int j=scheduled.size()-1;j>=0;j--) begin
        if(j!=pick[0] && j!=pick[1]) continue;
        t=scheduled[j]; q=transactions[t]; age.delete(t);
        if(q.op.write_en) begin
          active_b=t; bid=q.op.id; bvalid=1;
          buser=BUW?replies[t].b_user:'0;
          bresp=resolve_code(q,replies[t].codes.size()?replies[t].codes[0]:0);
        end else begin
          int k;
          k=progress[t]; active_r=t; rid=q.op.id; rvalid=1;
          rlast=k+1==q.op.beats.size();
          rdata=k<replies[t].data.size()?replies[t].data[k]:'0;
          ruser=(RUW && k<replies[t].r_user.size())?replies[t].r_user[k]:'0;
          rresp=resolve_code(q,k<replies[t].codes.size()?replies[t].codes[k]:0);
          if(!allow_interleave) hold_read=t;
        end
        scheduled.delete(j);
      end
      @(posedge clk);
      take_b=bvalid && bready===1; take_r=rvalid && rready===1;
      take_aw=awready && awvalid===1; take_ar=arready && arvalid===1;
      take_w=wready && wvalid===1;
      if(take_b) begin
        t=active_b; void'(order_b[bid].pop_front()); nw--;
        if(!order_b[bid].size()) order_b.delete(bid);
        transactions.delete(t); replies.delete(t); external_tickets.delete(t);
        progress.delete(t);
      end
      if(take_r) begin
        t=active_r;
        if(manage && reservations.exists(rid) && reservations[rid].ticket==t) begin
          if(rresp!==2'b01) begin
            reservations.delete(rid); armed.delete(rid);
          end else if(rlast) armed[rid]=1;
        end
        if(rlast) begin
          void'(order_r[rid].pop_front()); nr--; hold_read=0;
          if(!order_r[rid].size()) order_r.delete(rid);
          transactions.delete(t); replies.delete(t); external_tickets.delete(t); progress.delete(t);
        end else begin
          if(progress[t]<replies[t].r_gaps.size())
            replies[t].delay_cycles=replies[t].r_gaps[progress[t]];
          progress[t]++; age[t]=0; scheduled.push_back(t);
        end
      end
      if(take_aw) begin
        q=sample_address(1); t=q.ticket; transactions[t]=q; progress[t]=0;
        if(!order_b.exists(q.op.id)) order_b[q.op.id]={};
        order_b[q.op.id].push_back(t); aw_fifo.push_back(t); nw++;
      end
      if(take_ar) begin
        q=sample_address(0); t=q.ticket;
        q.managed_exclusive=manage;
        local_code=2'b00;
        if(local_store) local_code=sparse_decode(q,local_region);
        q.exclusive_unsupported=q.exclusive && local_store && local_code==0 &&
                                !local_region.supports_exclusive;
        if(manage && q.exclusive && !q.exclusive_unsupported) begin
          reservations.delete(q.op.id); armed.delete(q.op.id);
          if(!q.malformed && local_code==0) begin
            reservations[q.op.id]=q; armed[q.op.id]=0;
          end
        end
        transactions[t]=q; progress[t]=0;
        if(!order_r.exists(q.op.id)) order_r[q.op.id]={};
        order_r[q.op.id].push_back(t); nr++;
        if(!local_store || (local_code==0 && local_region.external_reply)) begin
          external_tickets[t]=1; captured.put(q);
        end else begin
          replies[t]=sparse_response(q,local_region,local_code);
          age[t]=0; scheduled.push_back(t);
        end
      end
      if(take_w) w_fifo.push_back({wdata,wstrb,wlast,wuser});
      while(aw_fifo.size() && w_fifo.size()) begin
        int k;
        t=aw_fifo[0]; k=progress[t]; beat_in=w_fifo.pop_front();
        if(local_store && ($isunknown({beat_in.last,beat_in.mask}) ||
            !selected_bytes_known(beat_in.data,beat_in.mask))) transactions[t].malformed=1;
        if(WUW) transactions[t].op.w_user.push_back(beat_in.user_bits);
        transactions[t].op.beats[k]=beat_in.data;
        transactions[t].op.strobes.push_back(beat_in.mask);
        progress[t]++;
        if(beat_in.last===1 || progress[t]==transactions[t].op.beats.size()) begin
          void'(aw_fifo.pop_front()); q=transactions[t];
          q.malformed|=beat_in.last!==1 || progress[t]!=q.op.beats.size() || !legal_operation(q.op);
          q.managed_exclusive=manage;
          if(manage)
            foreach(q.op.strobes[j]) if($isunknown(q.op.strobes[j])) q.malformed=1;
          local_code=2'b00;
          if(local_store) local_code=sparse_decode(q,local_region);
          q.exclusive_unsupported=q.exclusive && local_store && local_code==0 &&
                                  !local_region.supports_exclusive;
          q.write_permitted=!q.malformed && (!q.exclusive || q.exclusive_unsupported);
          if(manage) begin
            if(q.exclusive && !q.exclusive_unsupported && reservations.exists(q.op.id)) begin
              q.write_permitted=!q.malformed && armed[q.op.id] &&
                                same_reservation(reservations[q.op.id],q);
              reservations.delete(q.op.id); armed.delete(q.op.id);
            end
            if(local_store) begin
              if(!local_code[1] && !local_region.external_reply &&
                 q.write_permitted && sparse_faults.size()) begin
                foreach(q.op.beats[j]) begin
                  local_code=sparse_beat_fault(q,j);
                  if(local_code[1]) break;
                end
              end
              if(local_code[1]) q.write_permitted=0;
            end
            if(q.write_permitted) begin
              invalidate_ids.delete();
              foreach(reservations[id]) begin
                if(touches(q.op,reservation_extent(reservations[id].op,granule)))
                  invalidate_ids.push_back(id);
              end
              foreach(invalidate_ids[j]) begin
                reservations.delete(invalidate_ids[j]); armed.delete(invalidate_ids[j]);
              end
            end
          end
          transactions[t]=q;
          if(!local_store || (local_code==0 && local_region.external_reply)) begin
            external_tickets[t]=1; captured.put(q);
          end else begin
            replies[t]=sparse_response(q,local_region,local_code);
            age[t]=0; scheduled.push_back(t);
          end
        end
      end
      // Keep response pins stable through the sampling edge.
      if(take_r) begin rvalid<=0; rlast<=0; end
      if(take_b) bvalid<=0;
    end
  endtask
  task automatic target();
    request_t q; reply_t r;
    if(target_running) $fatal(1,"Target already started");
    target_running=1;
    forever begin
      target_idle();
      if(sparse_mode && sparse_clear_on_reset && rst_n!==1) sparse_bytes.delete();
      wait(rst_n===1);
      fork begin
        fork
          target_epoch();
          wait(rst_n!==1);
        join_any
        disable fork;
      end join
      while(captured.try_get(q)) begin end
      while(pending.try_get(r)) discarded_replies++;
    end
  endtask

  // Opt-in checks use the actual instance widths.
  bit strict_pins=0;
  function automatic bit selected_bytes_known(input logic [DW-1:0] value,
                                               input logic [DW/8-1:0] lanes);
    for(int k=0;k<DW/8;k++)
      if(lanes[k] && $isunknown(value[k*8+:8])) return 0;
    return 1;
  endfunction
  a_wide_control: assert property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (1'b1) |-> (!$isunknown({awvalid,awready,wvalid,wready,bvalid,bready,arvalid,arready,rvalid,rready})));
  c_wide_control: cover property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (1'b1));
  a_wide_aw_payload: assert property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (awvalid) |-> (!$isunknown({awaddr,awid,awlen,awsize,awburst,awcache,awqos,awregion,awprot,awlock,(AWUW>0 ? awuser : 1'b0)}) &&
      awsize<=$clog2(B) && awburst!=3 &&
      (awburst!=0 || awlen<16) &&
      (awburst!=2 || ((awlen inside {1,3,7,15}) &&
        (awaddr & ((AW'(1)<<awsize)-1'b1))==0))));
  c_wide_aw_payload: cover property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (awvalid));
  a_wide_aw_hold: assert property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (awvalid && !awready) |=> (awvalid && $stable({awaddr,awid,awlen,awsize,awburst,awcache,awqos,awregion,awprot,awlock,(AWUW>0 ? awuser : 1'b0)})));
  c_wide_aw_hold: cover property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (awvalid && !awready));
  a_wide_ar_payload: assert property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (arvalid) |-> (!$isunknown({araddr,arid,arlen,arsize,arburst,arcache,arqos,arregion,arprot,arlock,(ARUW>0 ? aruser : 1'b0)}) &&
      arsize<=$clog2(B) && arburst!=3 &&
      (arburst!=0 || arlen<16) &&
      (arburst!=2 || ((arlen inside {1,3,7,15}) &&
        (araddr & ((AW'(1)<<arsize)-1'b1))==0))));
  c_wide_ar_payload: cover property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (arvalid));
  a_wide_ar_hold: assert property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (arvalid && !arready) |=> (arvalid && $stable({araddr,arid,arlen,arsize,arburst,arcache,arqos,arregion,arprot,arlock,(ARUW>0 ? aruser : 1'b0)})));
  c_wide_ar_hold: cover property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (arvalid && !arready));
  a_wide_b_payload: assert property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (bvalid) |-> (!$isunknown({bid,bresp,(BUW>0 ? buser : 1'b0)})));
  c_wide_b_payload: cover property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (bvalid));
  a_wide_b_hold: assert property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (bvalid && !bready) |=> (bvalid && $stable({bid,bresp,(BUW>0 ? buser : 1'b0)})));
  c_wide_b_hold: cover property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (bvalid && !bready));
  a_wide_r_payload: assert property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (rvalid) |-> (!$isunknown({rid,rresp,rlast,(RUW>0 ? ruser : 1'b0)})));
  c_wide_r_payload: cover property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (rvalid));
  a_wide_r_hold: assert property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (rvalid && !rready) |=> (rvalid && $stable({rdata,rid,rresp,rlast,(RUW>0 ? ruser : 1'b0)})));
  c_wide_r_hold: cover property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (rvalid && !rready));
  a_wide_w_payload: assert property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (wvalid) |-> (!$isunknown({wstrb,wlast,(WUW>0 ? wuser : 1'b0)}) && selected_bytes_known(wdata,wstrb)));
  c_wide_w_payload: cover property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (wvalid));
  a_wide_w_hold: assert property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (wvalid && !wready) |=> (wvalid && $stable({wdata,wstrb,wlast,(WUW>0 ? wuser : 1'b0)})));
  c_wide_w_hold: cover property (@(posedge clk) disable iff (rst_n!==1'b1 || !strict_pins)
    (wvalid && !wready));
endinterface
