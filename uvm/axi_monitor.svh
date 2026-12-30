// SPDX-License-Identifier: Apache-2.0
// New object per observation. No dependency on the driver or sequence item.
class axi_transfer extends uvm_sequence_item;
  time started,finished;
  bit aborted_by_reset,malformed;
  longint unsigned start_cycle;
  logic [31:0] words[$];
  logic [31:0] address;
  logic [3:0] id;
  logic write_en;
  logic [7:0] length;
  logic [2:0] size;
  logic [1:0] burst;
  logic [2:0] prot;
  logic [3:0] cache;
  logic [3:0] qos;
  logic [3:0] region;
  logic exclusive;
  logic [3:0] strobes[$];
  logic [1:0] responses[$];
  logic last[$];
  string reason;
  `uvm_object_utils(axi_transfer)
  virtual function void do_copy(uvm_object rhs);
    axi_transfer source;
    if(!$cast(source,rhs) || source==null) begin
      `uvm_fatal("COPY","Unexpected transaction type")
      return;
    end
    super.do_copy(rhs);
    started=source.started;
    finished=source.finished;
    aborted_by_reset=source.aborted_by_reset;
    malformed=source.malformed;
    start_cycle=source.start_cycle;
    words=source.words;
    address=source.address;
    id=source.id;
    write_en=source.write_en;
    length=source.length;
    size=source.size;
    burst=source.burst;
    prot=source.prot;
    cache=source.cache;
    qos=source.qos;
    region=source.region;
    exclusive=source.exclusive;
    strobes=source.strobes;
    responses=source.responses;
    last=source.last;
    reason=source.reason;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    axi_transfer other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(words!==other.words) return 0;
    if(address!==other.address) return 0;
    if(id!==other.id) return 0;
    if(write_en!==other.write_en) return 0;
    if(length!==other.length) return 0;
    if(size!==other.size) return 0;
    if(burst!==other.burst) return 0;
    if(prot!==other.prot) return 0;
    if(cache!==other.cache) return 0;
    if(qos!==other.qos) return 0;
    if(region!==other.region) return 0;
    if(exclusive!==other.exclusive) return 0;
    if(strobes!==other.strobes) return 0;
    if(responses!==other.responses) return 0;
    if(last!==other.last) return 0;
    return 1;
  endfunction
  virtual function string convert2string();
    string text; text="axi_transfer";
    text={text,$sformatf(" started=%0h",started)};
    text={text,$sformatf(" finished=%0h",finished)};
    text={text,$sformatf(" aborted_by_reset=%0h",aborted_by_reset)};
    text={text,$sformatf(" malformed=%0h",malformed)};
    text={text,$sformatf(" start_cycle=%0h",start_cycle)};
    foreach(words[i]) text={text,$sformatf(" words[%0d]=%0h",i,words[i])};
    text={text,$sformatf(" address=%0h",address)};
    text={text,$sformatf(" id=%0h",id)};
    text={text,$sformatf(" write_en=%0h",write_en)};
    text={text,$sformatf(" length=%0h",length)};
    text={text,$sformatf(" size=%0h",size)};
    text={text,$sformatf(" burst=%0h",burst)};
    text={text,$sformatf(" prot=%0h",prot)};
    text={text,$sformatf(" cache=%0h",cache)};
    text={text,$sformatf(" qos=%0h",qos)};
    text={text,$sformatf(" region=%0h",region)};
    text={text,$sformatf(" exclusive=%0h",exclusive)};
    foreach(strobes[i]) text={text,$sformatf(" strobes[%0d]=%0h",i,strobes[i])};
    foreach(responses[i]) text={text,$sformatf(" responses[%0d]=%0h",i,responses[i])};
    foreach(last[i]) text={text,$sformatf(" last[%0d]=%0h",i,last[i])};
    text={text," ",reason};
    return text;
  endfunction
  virtual function void do_record(uvm_recorder recorder);
    super.do_record(recorder);
    recorder.record_field("started",started,$bits(started),UVM_HEX);
    recorder.record_field("finished",finished,$bits(finished),UVM_HEX);
    recorder.record_field("aborted_by_reset",aborted_by_reset,$bits(aborted_by_reset),UVM_HEX);
    recorder.record_field("malformed",malformed,$bits(malformed),UVM_HEX);
    recorder.record_field("start_cycle",start_cycle,$bits(start_cycle),UVM_HEX);
    foreach(words[i]) recorder.record_field($sformatf("words[%0d]",i),words[i],$bits(words[i]),UVM_HEX);
    recorder.record_field("address",address,$bits(address),UVM_HEX);
    recorder.record_field("id",id,$bits(id),UVM_HEX);
    recorder.record_field("write_en",write_en,$bits(write_en),UVM_HEX);
    recorder.record_field("length",length,$bits(length),UVM_HEX);
    recorder.record_field("size",size,$bits(size),UVM_HEX);
    recorder.record_field("burst",burst,$bits(burst),UVM_HEX);
    recorder.record_field("prot",prot,$bits(prot),UVM_HEX);
    recorder.record_field("cache",cache,$bits(cache),UVM_HEX);
    recorder.record_field("qos",qos,$bits(qos),UVM_HEX);
    recorder.record_field("region",region,$bits(region),UVM_HEX);
    recorder.record_field("exclusive",exclusive,$bits(exclusive),UVM_HEX);
    foreach(strobes[i]) recorder.record_field($sformatf("strobes[%0d]",i),strobes[i],$bits(strobes[i]),UVM_HEX);
    foreach(responses[i]) recorder.record_field($sformatf("responses[%0d]",i),responses[i],$bits(responses[i]),UVM_HEX);
    foreach(last[i]) recorder.record_field($sformatf("last[%0d]",i),last[i],$bits(last[i]),UVM_HEX);
    recorder.record_string("reason",reason);
  endfunction
  function new(string name="axi_transfer");
    super.new(name); started=$time;
  endfunction
endclass

class axi_monitor extends uvm_monitor;
  `uvm_component_utils(axi_monitor)
  axi_cfg cfg;
  uvm_analysis_port #(axi_sample) samples;
  typedef axi_transfer transfer_t;
  uvm_analysis_port #(transfer_t) transfers,internal_ap;
  uvm_analysis_port #(int unsigned) outstanding_ap;
  bit in_reset=1;
  int unsigned outstanding;
  longint unsigned cycle_count;
  protected transfer_t active_items[$];
  protected uvm_phase current_phase;
  function transfer_t begin_transfer(string label);
    transfer_t item;
    item=transfer_t::type_id::create(label);
    item.start_cycle=cycle_count;
    if(!outstanding) current_phase.raise_objection(this,"receiving");
    active_items.push_back(item);
    outstanding=active_items.size(); outstanding_ap.write(outstanding);
    return item;
  endfunction
  virtual function void post_observe(transfer_t item);
  endfunction
  function void publish(transfer_t item);
    int index;
    index=-1;
    foreach(active_items[j]) if(active_items[j]==item) begin index=j; break; end
    if(index<0) return;
    active_items.delete(index);
    item.finished=$time; outstanding=active_items.size();
    if(item.aborted_by_reset) item.reason="reset";
    else if(item.malformed && !item.reason.len()) item.reason="framing";
    internal_ap.write(item);
    post_observe(item);
    if(cfg.trace_en) `uvm_info("OBSERVED",item.convert2string(),UVM_MEDIUM)
    if(cfg.en_monitor_ap) transfers.write(item);
    outstanding_ap.write(outstanding);
    if(!outstanding) current_phase.drop_objection(this,"received");
  endfunction
  function void terminate_partial(bit reset,string reason="framing");
    while(active_items.size()) begin
      transfer_t partial;
      partial=active_items[0]; partial.aborted_by_reset=reset; partial.malformed=!reset; partial.reason=reason;
      publish(partial);
    end
    flush_decoder();
  endfunction
  function new(string name,uvm_component parent);
    super.new(name,parent); transfers=new("transfers",this);
    internal_ap=new("internal_ap",this);
    outstanding_ap=new("outstanding_ap",this); samples=new("samples",this);
  endfunction
  task run_phase(uvm_phase phase);
    axi_sample pkt;
    current_phase=phase;
    if(cfg.drain_time_ns) phase.phase_done.set_drain_time(this,cfg.drain_time_ns*1ns);
    flush_decoder();
    forever begin
      @(cfg.vif.mon);
      cycle_count++;
      if(cfg.vif.mon.rst_n!==1) begin
        if(!in_reset) terminate_partial(1);
        in_reset=1; continue;
      end
      in_reset=0;
      if(cfg.decode_limit && active_items.size() &&
         cycle_count-active_items[0].start_cycle>=cfg.decode_limit)
        expire_pending();
      pkt=axi_sample::type_id::create("pkt");
      pkt.stamp=$time;
      pkt.awaddr=cfg.vif.mon.awaddr;
      pkt.awvalid=cfg.vif.mon.awvalid;
      pkt.awlen=cfg.vif.mon.awlen;
      pkt.awsize=cfg.vif.mon.awsize;
      pkt.awburst=cfg.vif.mon.awburst;
      pkt.awid=cfg.vif.mon.awid;
      pkt.wvalid=cfg.vif.mon.wvalid;
      pkt.wdata=cfg.vif.mon.wdata;
      pkt.wstrb=cfg.vif.mon.wstrb;
      pkt.wlast=cfg.vif.mon.wlast;
      pkt.bready=cfg.vif.mon.bready;
      pkt.arvalid=cfg.vif.mon.arvalid;
      pkt.araddr=cfg.vif.mon.araddr;
      pkt.arlen=cfg.vif.mon.arlen;
      pkt.arsize=cfg.vif.mon.arsize;
      pkt.arburst=cfg.vif.mon.arburst;
      pkt.arid=cfg.vif.mon.arid;
      pkt.rready=cfg.vif.mon.rready;
      pkt.awready=cfg.vif.mon.awready;
      pkt.wready=cfg.vif.mon.wready;
      pkt.bvalid=cfg.vif.mon.bvalid;
      pkt.bresp=cfg.vif.mon.bresp;
      pkt.bid=cfg.vif.mon.bid;
      pkt.arready=cfg.vif.mon.arready;
      pkt.rvalid=cfg.vif.mon.rvalid;
      pkt.rdata=cfg.vif.mon.rdata;
      pkt.rresp=cfg.vif.mon.rresp;
      pkt.rlast=cfg.vif.mon.rlast;
      pkt.rid=cfg.vif.mon.rid;
      pkt.awprot=cfg.vif.mon.awprot;
      pkt.awcache=cfg.vif.mon.awcache;
      pkt.awqos=cfg.vif.mon.awqos;
      pkt.awregion=cfg.vif.mon.awregion;
      pkt.awlock=cfg.vif.mon.awlock;
      pkt.arprot=cfg.vif.mon.arprot;
      pkt.arcache=cfg.vif.mon.arcache;
      pkt.arqos=cfg.vif.mon.arqos;
      pkt.arregion=cfg.vif.mon.arregion;
      pkt.arlock=cfg.vif.mon.arlock;
      decode_step(pkt);
      samples.write(pkt);
    end
  endtask

  transfer_t aw[$],reads[16][$],writes[16][$];
  axi_sample buffered_w[$];
  transfer_t unmatched_w;
  int unsigned late_r[16],late_b[16];
  logic [3:0] late_aw[$];
  int unsigned missing_aw;
  bit drain_w;
  function void timed_out(transfer_t item);
    item.malformed=1; item.reason="timeout";
    publish(item);
  endfunction
  function bit expired(transfer_t item);
    if(item==null) return 0;
    return cycle_count-item.start_cycle>=cfg.decode_limit;
  endfunction
  function void expire_pending();
    transfer_t item;
    for(int i=0;i<16;i++) begin
      while(reads[i].size() && expired(reads[i][0])) begin
        timed_out(reads[i].pop_front()); late_r[i]++;
      end
      while(writes[i].size() && expired(writes[i][0])) begin
        timed_out(writes[i].pop_front()); late_b[i]++;
      end
    end
    while(aw.size() && expired(aw[0])) begin
      item=aw.pop_front(); late_aw.push_back(item.id); timed_out(item);
    end
    if(expired(unmatched_w)) begin
      // Preserve the number of missing addresses, not stale payload objects.
      drain_w=0;
      foreach(buffered_w[i]) begin
        unmatched_w.words.push_back(buffered_w[i].wdata);
        unmatched_w.strobes.push_back(buffered_w[i].wstrb);
        unmatched_w.last.push_back(buffered_w[i].wlast);
        drain_w=buffered_w[i].wlast!==1;
        if(!drain_w) missing_aw++;
      end
      if(drain_w) missing_aw++;
      buffered_w.delete(); timed_out(unmatched_w); unmatched_w=null;
    end
  endfunction
  function void flush_decoder();
    aw.delete(); buffered_w.delete(); unmatched_w=null;
    late_aw.delete(); missing_aw=0; drain_w=0;
    foreach(late_r[i]) begin late_r[i]=0; late_b[i]=0; end
    for(int i=0;i<16;i++) begin writes[i].delete(); reads[i].delete(); end
  endfunction

  function transfer_t header(axi_sample p,bit wr);
    transfer_t item;
    if(wr && unmatched_w!=null) begin item=unmatched_w; unmatched_w=null; end
    else item=begin_transfer("burst");
    item.write_en=wr;
    item.id=wr?p.awid:p.arid; item.address=wr?p.awaddr:p.araddr;
    item.size=wr?p.awsize:p.arsize; item.length=wr?p.awlen:p.arlen;
    item.burst=wr?p.awburst:p.arburst; item.prot=wr?p.awprot:p.arprot;
    item.qos=wr?p.awqos:p.arqos; item.region=wr?p.awregion:p.arregion;
    item.cache=wr?p.awcache:p.arcache; item.exclusive=wr?p.awlock:p.arlock;
    if($isunknown({item.id,item.address,item.size,item.length,item.burst,item.exclusive}) ||
       item.size>2 || item.burst==3 || (item.burst==0 && item.length>15) ||
       (item.burst==2 && (!(item.length inside {1,3,7,15}) ||
                        item.address%(1<<item.size))) ||
       (item.burst==1 && (int'(item.address[11:0])>>item.size)+item.length+1>(4096>>item.size))) begin
      item.malformed=1; item.reason="invalid burst header";
    end
    return item;
  endfunction
  function void decode_step(axi_sample p);

    transfer_t item;
    if(p.awvalid===1 && p.awready===1) begin
      if(missing_aw) begin
        missing_aw--;
        if(!$isunknown(p.awid)) late_b[p.awid]++;
      end else aw.push_back(header(p,1));
    end
    if(p.wvalid===1 && p.wready===1) begin
      axi_sample copy;
      copy=new("w");
      copy.stamp=p.stamp; copy.wdata=p.wdata; copy.wstrb=p.wstrb; copy.wlast=p.wlast;
      if(drain_w) drain_w=p.wlast!==1;
      else if(late_aw.size()) begin
        if(p.wlast===1) begin
          logic [3:0] old_id;
          old_id=late_aw.pop_front();
          if(!$isunknown(old_id)) late_b[old_id]++;
        end
      end else buffered_w.push_back(copy);
    end
    while(aw.size() && buffered_w.size()) begin
      axi_sample beat;
      beat=buffered_w.pop_front(); item=aw[0];
      if(beat.stamp<item.started) item.started=beat.stamp;
      item.words.push_back(beat.wdata); item.strobes.push_back(beat.wstrb);
      item.last.push_back(beat.wlast);
      if($isunknown({beat.wlast,beat.wstrb})) item.malformed=1;
      if(beat.wlast===1 || item.words.size()>item.length) begin
        void'(aw.pop_front());
        item.malformed|=beat.wlast!==1 || item.words.size()!=int'(item.length)+1;
        if(!$isunknown(item.id)) writes[item.id].push_back(item);
        else begin item.malformed=1; publish(item); end
      end
    end
    if(buffered_w.size() && unmatched_w==null)
      unmatched_w=begin_transfer("early_w");
    if(p.arvalid===1 && p.arready===1) begin
      item=header(p,0);
      if($isunknown(p.arid)) publish(item);
      else reads[p.arid].push_back(item);
    end
    if(p.bvalid===1 && p.bready===1) begin
      if(!$isunknown(p.bid) && late_b[p.bid]) late_b[p.bid]--;
      else begin
        if($isunknown(p.bid) || !writes[p.bid].size()) begin
          item=begin_transfer("unmatched_b"); item.write_en=1; item.id=p.bid;
          item.malformed=1; item.reason="unmatched B response";
        end else item=writes[p.bid].pop_front();
        item.responses.push_back(p.bresp); item.malformed|=$isunknown(p.bresp); publish(item);
      end
    end
    if(p.rvalid===1 && p.rready===1) begin
      if(!$isunknown(p.rid) && late_r[p.rid]) begin
        if(p.rlast===1) late_r[p.rid]--;
      end else if($isunknown(p.rid) || !reads[p.rid].size()) begin
        item=begin_transfer("unmatched_r"); item.write_en=0; item.id=p.rid;
        item.words.push_back(p.rdata); item.responses.push_back(p.rresp); item.last.push_back(p.rlast);
        item.malformed=1; item.reason="unmatched R response"; publish(item);
      end else begin
        item=reads[p.rid][0]; item.words.push_back(p.rdata);
        item.responses.push_back(p.rresp); item.last.push_back(p.rlast);
        item.malformed|=$isunknown({p.rlast,p.rresp});
        if(p.rlast===1 || item.words.size()>item.length) begin
          void'(reads[p.rid].pop_front());
          item.malformed|=p.rlast!==1 || item.words.size()!=int'(item.length)+1;
          publish(item);
        end
      end
    end
  endfunction
endclass
