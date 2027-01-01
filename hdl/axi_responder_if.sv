// SPDX-License-Identifier: Apache-2.0
package axi_responder_pkg;
  timeunit 1ns; timeprecision 1ps;
  function automatic bit valid_exclusive_granule(input int granule);
    return !$isunknown(granule) && granule>=0 && granule<=128 &&
           (granule==0 || (granule & (granule-1))==0);
  endfunction

  class packet;
    longint unsigned ticket;
    int unsigned epoch;
    bit needs_reply;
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
  bit flush_on_reset=0;
  int unsigned reset_epoch=0;
  bit ticket_mode=0;
  longint unsigned due[longint unsigned];
  packet issued[longint unsigned],answers[longint unsigned];
  task automatic next_reply(output packet p);
    if(blocking_reply) replies.get(p);
    else if(!replies.try_get(p)) p=new();
  endtask

  packet awq[$],arq[$],bq[$];
  bit automatic_exclusive=1;
  int exclusive_granule_bytes=0;
  int unsigned active_exclusive_granule;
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
  function automatic bit strobed_reservation_overlap(packet wr, packet rd);
    longint unsigned size, span, first_byte, wrap_base, word_base, byte_address;
    longint unsigned watch_mask, watch_low, watch_high;
    int unsigned read_span;
    read_span=rd.count << rd.meta[2:0];
    watch_mask=64'(active_exclusive_granule)-1;
    if(read_span>active_exclusive_granule) watch_mask=64'(read_span)-1;
    watch_low=lower_bound(rd) & ~watch_mask;
    watch_high=upper_bound(rd) | watch_mask;
    size=64'd1 << wr.meta[2:0];
    span=size*wr.count;
    first_byte=wr.address & ~(size-1);
    wrap_base=lower_bound(wr);
    foreach(wr.mask[i]) begin
      word_base=first_byte;
      case(wr.meta[4:3])
        1: word_base+=i*size;
        2: word_base=wrap_base+(first_byte-wrap_base+i*size)%span;
        default: ;
      endcase
      word_base &= ~64'd3;
      for(int lane=0; lane<4; lane++) begin
        byte_address=word_base+lane;
        if(wr.mask[i][lane]===1'b1 && byte_address>=watch_low &&
           byte_address<=watch_high) return 1;
      end
    end
    return 0;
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
    a.side.push_back((!a.meta[5] || matched) &&
                     (active_exclusive_granule==0 || a.code<2));
    if((a.meta[5] && !matched) ||
       (active_exclusive_granule!=0 && a.code>=2)) return;
    if(matched && !a.code) a.code=1;
    for(int j=0;j<16;j++) if(reservation.exists(j)) begin
      previous=reservation[j];
      if(active_exclusive_granule!=0) begin
        if(strobed_reservation_overlap(a,previous)) reservation.delete(j);
      end else if(lower_bound(a)<=upper_bound(previous) &&
                  lower_bound(previous)<=upper_bound(a)) reservation.delete(j);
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
        arq.push_back(a); notify_request(a,ticket_mode);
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
          void'(awq.pop_front()); bq.push_back(a); notify_request(a,ticket_mode);
        end
      end
    end
  endtask
  task automatic drive_b();
    packet a,p;
    if(ticket_mode) begin ordered_b(); return; end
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
    if(ticket_mode) begin ordered_r(); return; end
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
    if(!valid_exclusive_granule(exclusive_granule_bytes))
      $fatal(1,"exclusive_granule_bytes must be zero or a power of two through 128");
    active_exclusive_granule=exclusive_granule_bytes;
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
      due.delete();
      issued.delete(); answers.delete();
      if(flush_on_reset) discard_queued();
    end
  endtask
  longint unsigned policy_cycle=0;

  always @(posedge clk) policy_cycle++;

  longint unsigned last_ticket=0;
  task automatic notify_request(input packet q,input bit reactive=0);
    packet snapshot;
    last_ticket++;
    q.ticket=last_ticket; q.epoch=reset_epoch;
    q.needs_reply=reactive;
    snapshot=new q;
    if(reactive) issued[q.ticket]=snapshot;
    requests.put(snapshot);
  endtask
  function automatic void discard_queued();
    packet old;
    while(requests.try_get(old)) begin end
    while(replies.try_get(old)) begin end
    while(read_replies.try_get(old)) begin end
  endfunction

  // Accept only the actual published handle from this interface and epoch.
  function automatic bit reply_to(input packet request,response);
    packet snapshot;
    longint unsigned key;
    if(request==null || response==null || rst_n!==1 || !ticket_mode) return 0;
    key=request.ticket;
    if(!request.needs_reply || request.epoch!=reset_epoch || !issued.exists(key) ||
       issued[key]!=request || answers.exists(key)) return 0;
    snapshot=new response;
    answers[key]=snapshot;
    issued.delete(key);
    due[key]=policy_cycle+snapshot.delay_cycles;
    return 1;
  endfunction

  function automatic bit eligible(input packet request);
    return answers.exists(request.ticket) && due[request.ticket]<=policy_cycle;
  endfunction
  function automatic packet take_answer(input packet request);
    packet result;
    result=answers[request.ticket];
    answers.delete(request.ticket);
    due.delete(request.ticket);
    return result;
  endfunction

  // Only the oldest burst per ID competes. Choose the next ready ID
  // cyclically, retaining VALID and all payload fields until handshake.
  function automatic int select_candidate(input bit write_side,input int cursor);
    bit [15:0] seen;
    int best,distance,rank_value;
    packet q;
    seen=0; best=-1; distance=16;
    for(int j=0;j<(write_side?bq.size():arq.size());j++) begin
      q=write_side?bq[j]:arq[j];
      if(seen[q.id]) continue;
      seen[q.id]=1;
      rank_value=(q.id+16-cursor)%16;
      if(rank_value<distance && eligible(q)) begin best=j; distance=rank_value; end
    end
    return best;
  endfunction

  task automatic ordered_b();
    int choice,cursor;
    packet q,r;
    cursor=0;
    forever begin
      @(negedge clk); bvalid=0;
      choice=select_candidate(1,cursor);
      if(choice<0) continue;
      q=bq[choice]; r=take_answer(q);
      bid=q.id;
      bresp=(r.code>=2)?r.code:(automatic_exclusive?q.code:r.code);
      bvalid=1;
      do @(posedge clk); while(bready!==1);
      cursor=(q.id+1)%16; bq.delete(choice);
    end
  endtask

  task automatic ordered_r();
    int choice,cursor;
    int unsigned beat[longint unsigned];
    packet q,r;
    cursor=0;
    forever begin
      @(negedge clk); rvalid=0; rlast=0;
      choice=select_candidate(0,cursor);
      if(choice<0) continue;
      q=arq[choice]; r=answers[q.ticket];
      if(!beat.exists(q.ticket)) beat[q.ticket]=0;
      rid=q.id; rdata=r.word(beat[q.ticket]);
      rresp=(automatic_exclusive && q.meta[5] && r.code==0)?1:r.code;
      rlast=beat[q.ticket]+1==q.count; rvalid=1;
      do @(posedge clk); while(rready!==1);
      cursor=(q.id+1)%16;
      if(rlast) begin
        beat.delete(q.ticket); arq.delete(choice); void'(take_answer(q));
      end else beat[q.ticket]++;
    end
  endtask
endinterface
