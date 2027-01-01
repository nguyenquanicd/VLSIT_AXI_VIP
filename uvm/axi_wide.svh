// SPDX-License-Identifier: Apache-2.0
// Source and target components can be instantiated independently.
class axi_wide_item #(int AW=40,DW=128,IW=8,AWUW=0,WUW=0,BUW=0,ARUW=0,RUW=0) extends uvm_sequence_item;
  typedef axi_wide_item #(AW,DW,IW,AWUW,WUW,BUW,ARUW,RUW) self_t;
  typedef axi_bus_types_pkg::geometry #(AW,DW,IW,AWUW,WUW,BUW,ARUW,RUW) types_t;
  `uvm_object_param_utils(self_t)
  typedef types_t::operation_t operation_t;
  typedef types_t::attributes_t attributes_t;
  operation_t operations[$];
  attributes_t attributes[$];
  typedef types_t::launch_timing_t launch_timing_t;
  launch_timing_t timing[$];
  typedef types_t::dependency_t dependency_t;
  dependency_t dependencies[$],success_dependencies[$];
  int unsigned skipped_operations[$];

  int unsigned budget=200000;
  int status;
  // Append exact byte spans as maximal aligned INCR bursts. Each burst stays
  // within one page. Read placeholders determine the requested byte count.
  function bit append_bytes(input bit wr,input bit [AW-1:0] address,
      input bit [IW-1:0] id,input logic [7:0] bytes[$],input attributes_t attr='0);
    bit [64:0] cursor,bound;
    int unsigned consumed,width,beats_left,sz,lane;
    if(!bytes.size() || attr.exclusive || (attributes.size() && attributes.size()!=operations.size()))
      return 0;
    cursor=address; bound=cursor+bytes.size();
    if(bound>(65'd1<<AW)) return 0;
    if(!attributes.size()) repeat(operations.size()) attributes.push_back('0);
    consumed=0;
    while(cursor<bound) begin
      operation_t op;
      width=1; sz=0;
      while(width<DW/8 && cursor%(2*width)==0 && cursor+2*width<=bound) begin
        width*=2; sz++;
      end
      op.write_en=wr; op.id=id; op.address=cursor[AW-1:0]; op.size=sz; op.kind=1;
      beats_left=(4096-cursor[11:0])/width;
      if(beats_left>256) beats_left=256;
      if(width<DW/8) beats_left=1;
      while(beats_left && cursor+width<=bound) begin
        logic [DW-1:0] value;
        logic [DW/8-1:0] lanes;
        value='0; lanes='0; lane=cursor%(DW/8);
        for(int j=0;j<width;j++) begin
          lanes[lane+j]=1;
          if(wr) value[8*(lane+j)+:8]=bytes[consumed+j];
        end
        op.beats.push_back(value);
        if(wr) op.strobes.push_back(lanes);
        cursor+=width; consumed+=width; beats_left--;
      end
      operations.push_back(op); attributes.push_back(attr);
    end
    return 1;
  endfunction
  // Each row starts a new exact-span plan, even for stride zero.
  function bit append_rows(input bit wr,input bit [AW-1:0] address,
      input longint signed stride,input int unsigned row_bytes,input bit [IW-1:0] id,
      input logic [7:0] payload[$],input bit enabled[$],input attributes_t attr='0);
    self_t plan;
    bit signed [96:0] cursor,delta;
    int unsigned consumed;
    if(!row_bytes || !payload.size() || payload.size()%row_bytes ||
       (enabled.size() && (!wr || enabled.size()!=payload.size())) ||
       (attributes.size() && attributes.size()!=operations.size())) return 0;
    plan=new("rows");
    cursor=address; delta=stride;
    for(int i=0;i<payload.size();i+=row_bytes) begin
      if(cursor<0 || cursor>=(97'd1<<AW)) return 0;
      if(!plan.append_bytes(wr,cursor[AW-1:0],id,payload[i:i+row_bytes-1],attr)) return 0;
      cursor+=delta;
    end
    consumed=0;
    if(enabled.size()) begin
      foreach(plan.operations[i]) begin
        operation_t op;
        op=plan.operations[i];
        foreach(op.strobes[j]) for(int lane=0;lane<DW/8;lane++) begin
          if(!op.strobes[j][lane]) continue;
          if(!enabled[consumed]) begin
            op.strobes[j][lane]=0;
            op.beats[j][8*lane+:8]='0;
          end
          consumed++;
        end
        plan.operations[i]=op;
      end
      if(consumed!=payload.size()) return 0;
    end
    if(!attributes.size()) repeat(operations.size()) attributes.push_back('0);
    foreach(plan.operations[i]) begin
      operations.push_back(plan.operations[i]); attributes.push_back(attr);
    end
    return 1;
  endfunction

  // One explicit burst. Byte arrays follow bus transfer order, skipping
  // lanes outside the requested geometry, including unaligned first beats.
  function bit append_burst(input bit wr,input bit [AW-1:0] address,
      input bit [IW-1:0] id,input int unsigned kind,size,count,
      input logic [7:0] bytes[$],input bit enabled[$],input attributes_t attr='0,
      input logic [(AWUW>0?AWUW:1)-1:0] aw_user='0,
      input logic [(ARUW>0?ARUW:1)-1:0] ar_user='0,
      input logic [(WUW>0?WUW:1)-1:0] w_user[$]={});
    operation_t op;
    int unsigned cursor,span;
    if(kind>2 || size>7 || !count || count>256 ||
       (attributes.size() && attributes.size()!=operations.size())) return 0;
    if(!wr && (bytes.size() || enabled.size())) return 0;
    if(enabled.size() && enabled.size()!=bytes.size()) return 0;
    if((!wr || !AWUW) && aw_user!=='0) return 0;
    if((wr || !ARUW) && ar_user!=='0) return 0;
    span=count<<size;
    if(attr.exclusive && (!(count inside {1,2,4,8,16}) || span>128 || address%span)) return 0;
    op.write_en=wr; op.address=address; op.id=id; op.kind=kind; op.size=size;
    op.aw_user=aw_user; op.ar_user=ar_user; op.w_user=w_user;
    repeat(count) op.beats.push_back('0);
    if(!types_t::legal_operation(op)) return 0;
    cursor=0;
    if(wr) foreach(op.beats[j]) begin
      logic [DW/8-1:0] mask;
      mask=types_t::operation_lanes(op,j);
      for(int k=0;k<DW/8;k++) if(mask[k]) begin
        if(cursor>=bytes.size()) return 0;
        if(enabled.size() && !enabled[cursor]) mask[k]=0;
        else op.beats[j][8*k+:8]=bytes[cursor];
        cursor++;
      end
      op.strobes.push_back(mask);
    end
    if(cursor!=bytes.size()) return 0;
    if(!attributes.size()) repeat(operations.size()) attributes.push_back('0);
    operations.push_back(op); attributes.push_back(attr);
    return 1;
  endfunction

  // Return per-byte RRESP even if another operation failed in this window.
  function bit unpack_burst(input int unsigned index,output logic [7:0] bytes[$],
      output logic [1:0] codes[$]);
    operation_t op;
    bytes.delete(); codes.delete();
    if(!(status inside {0,2}) || index>=operations.size()) return 0;
    op=operations[index];
    if(op.write_en || !types_t::legal_operation(op) ||
       op.responses.size()!=op.beats.size()) return 0;
    foreach(op.beats[j]) begin
      logic [DW/8-1:0] mask;
      mask=types_t::operation_lanes(op,j);
      for(int k=0;k<DW/8;k++) if(mask[k]) begin
        bytes.push_back(op.beats[j][8*k+:8]);
        codes.push_back(op.responses[j]);
      end
    end
    return 1;
  endfunction

  localparam bit [7:0] READ_MISSING=1,READ_SLVERR=2,READ_DECERR=4,
                       READ_INVALID_RESP=8,READ_UNKNOWN_BYTE=16;
  function bit read_results(input int unsigned index,output logic [7:0] bytes[$],
      output logic [1:0] codes[$],output bit [7:0] flags[$]);
    operation_t op;
    bit exclusive;
    bytes.delete(); codes.delete(); flags.delete();
    if(!(status inside {0,2,3,4,5}) || index>=operations.size() ||
       (attributes.size() && attributes.size()!=operations.size())) return 0;
    op=operations[index];
    if(op.write_en || !types_t::legal_operation(op) || op.responses.size()>op.beats.size()) return 0;
    exclusive=attributes.size() && attributes[index].exclusive;
    foreach(op.beats[j]) begin
      logic [DW/8-1:0] lanes;
      logic [1:0] code;
      bit [7:0] flag;
      lanes=types_t::operation_lanes(op,j);
      code='x; flag=0;
      if(j>=op.responses.size()) flag=READ_MISSING;
      else begin
        code=op.responses[j];
        case(code)
          2'b00: ;
          2'b01: if(!exclusive) flag=READ_INVALID_RESP;
          2'b10: flag=READ_SLVERR;
          2'b11: flag=READ_DECERR;
          default: flag=READ_INVALID_RESP;
        endcase
      end
      for(int k=0;k<DW/8;k++) if(lanes[k]) begin
        logic [7:0] value;
        bit [7:0] byte_flag;
        value=op.beats[j][8*k+:8];
        byte_flag=flag;
        if(!byte_flag && $isunknown(value)) byte_flag=READ_UNKNOWN_BYTE;
        bytes.push_back(byte_flag?'x:value);
        codes.push_back(code); flags.push_back(byte_flag);
      end
    end
    return 1;
  endfunction

  function bit read_bytes(input int unsigned first,count,output logic [7:0] bytes[$]);
    bytes.delete();
    if(status || !count || first>=operations.size() || count>operations.size()-first) return 0;
    for(int i=first;i<first+count;i++) begin
      operation_t op;
      int width;
      op=operations[i]; width=1<<op.size;
      if(op.write_en || op.kind!=1 || op.address%width || width>DW/8 ||
         op.responses.size()!=op.beats.size()) begin bytes.delete(); return 0; end
      foreach(op.beats[j]) begin
        int lane;
        lane=(op.address+j*width)%(DW/8);
        for(int k=0;k<width;k++) bytes.push_back(op.beats[j][8*(lane+k)+:8]);
      end
    end
    return 1;
  endfunction
  time started,finished;
  function new(string name="axi_wide_item");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    self_t src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Incompatible window type")
    super.do_copy(rhs);
    operations=src.operations;
    attributes=src.attributes;
    timing=src.timing;
    dependencies=src.dependencies;
    success_dependencies=src.success_dependencies;
    skipped_operations=src.skipped_operations;
    budget=src.budget;
    status=src.status;
    started=src.started;
    finished=src.finished;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    self_t other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(operations!==other.operations) return 0;
    if(attributes!==other.attributes || timing!==other.timing ||
       dependencies!==other.dependencies || success_dependencies!==other.success_dependencies ||
       skipped_operations!==other.skipped_operations) return 0;
    if(budget!==other.budget) return 0;
    if(status!==other.status) return 0;
    return 1;
  endfunction
  virtual function string convert2string();
    return $sformatf("axi window count=%0d status=%0d start=%0t end=%0t",operations.size(),status,started,finished);
  endfunction
  virtual function void do_record(uvm_recorder recorder);
    super.do_record(recorder);
    recorder.record_string("window",convert2string());
  endfunction
endclass

class axi_wide_seq #(int AW=40,DW=128,IW=8,AWUW=0,WUW=0,BUW=0,ARUW=0,RUW=0) extends uvm_sequence #(axi_wide_item #(AW,DW,IW,AWUW,WUW,BUW,ARUW,RUW));
  typedef axi_wide_seq #(AW,DW,IW,AWUW,WUW,BUW,ARUW,RUW) self_t;
  typedef axi_wide_item #(AW,DW,IW,AWUW,WUW,BUW,ARUW,RUW) item_t;
  `uvm_object_param_utils(self_t)
  item_t command;
  function new(string name="axi_wide_seq");
    super.new(name);
    command=item_t::type_id::create("command");
  endfunction
  virtual task body();
    if(command==null) `uvm_fatal("COMMAND","Missing window")
    start_item(command);
    finish_item(command);
  endtask
endclass

// Use the same driver and scoreboard data for native AXI4-Lite pin links.
class axi_lite_seq #(int AW=32,DW=32,IW=0)
    extends axi_wide_seq #((AW<12?12:AW),DW,(IW>0?IW:1));
  typedef axi_lite_seq #(AW,DW,IW) self_t;
  typedef axi_bus_types_pkg::geometry #((AW<12?12:AW),DW,(IW>0?IW:1)) types_t;
  typedef types_t::operation_t operation_t;
  typedef types_t::attributes_t attributes_t;
  localparam int ID_BITS=IW>0?IW:1;
  `uvm_object_param_utils(self_t)

  function new(string name="axi_lite_seq");
    super.new(name);
  endfunction

  function bit append_access(input bit write_en,input logic [AW-1:0] address,
      input logic [DW-1:0] data='0,input logic [DW/8-1:0] strobes='1,
      input logic [2:0] prot='0,input logic [ID_BITS-1:0] id='0);
    operation_t op;
    attributes_t attrs;
    if(command==null || AW<1 || AW>64 || !(DW inside {32,64}) || IW<0 ||
       $isunknown({address,prot,id}) || (IW==0 && id!=0) ||
       (command.attributes.size() && command.attributes.size()!=command.operations.size())) return 0;
    op.write_en=write_en; op.address=address; op.id=id; op.kind=1; op.size=$clog2(DW/8);
    op.beats.push_back(write_en?data:'0);
    if(write_en) op.strobes.push_back(strobes);
    if(!types_t::legal_operation(op)) return 0;
    if(!command.attributes.size()) repeat(command.operations.size()) command.attributes.push_back('0);
    attrs='0; attrs.prot=prot;
    command.attributes.push_back(attrs);
    command.operations.push_back(op);
    return 1;
  endfunction
endclass

// One exclusive read followed by a byte-masked conditional write.
// The sequencer remains available between operations to permit contention.
class axi_wide_rmw_seq #(int AW=40,DW=128,IW=8,AWUW=0,WUW=0,BUW=0,ARUW=0,RUW=0) extends uvm_sequence #(axi_wide_item #(AW,DW,IW,AWUW,WUW,BUW,ARUW,RUW));
  typedef axi_wide_rmw_seq #(AW,DW,IW,AWUW,WUW,BUW,ARUW,RUW) self_t;
  typedef axi_wide_item #(AW,DW,IW,AWUW,WUW,BUW,ARUW,RUW) item_t;
  typedef axi_bus_types_pkg::geometry #(AW,DW,IW,AWUW,WUW,BUW,ARUW,RUW) types_t;
  typedef types_t::operation_t op_t;
  typedef types_t::attributes_t attr_t;
  `uvm_object_param_utils(self_t)
  bit [AW-1:0] address;
  bit [IW-1:0] id;
  bit [2:0] size=$clog2(DW/8);
  bit [1:0] kind=1;
  logic [(AWUW>0?AWUW:1)-1:0] aw_user='0;
  logic [(ARUW>0?ARUW:1)-1:0] ar_user='0;
  logic [(WUW>0?WUW:1)-1:0] w_user[$];
  attr_t attributes;
  logic [7:0] replacement[$],original[$];
  bit enabled[$];
  int unsigned retries,budget=200000,attempts;
  item_t history[$];
  int status;
  function new(string name="axi_wide_rmw_seq");
    super.new(name);
  endfunction
  virtual function logic [7:0] updated_byte(int index,logic [7:0] old_value);
    return replacement[index];
  endfunction
  virtual task body();
    int width,count,n;
    attr_t attr;
    op_t rd;
    item_t window;
    history.delete(); original.delete(); status=1; attempts=0;
    width=1<<size; count=replacement.size(); n=count/width;
    if(!budget || !count || count>128 || width>DW/8 || count%width ||
       !(n inside {1,2,4,8,16}) || address%count || !(kind inside {1,2}) ||
       (kind==2 && n==1) || (enabled.size() && enabled.size()!=count)) return;
    if(w_user.size() && (!WUW || w_user.size()!=n)) return;
    rd.ar_user=ARUW?ar_user:'0;
    attr=attributes; attr.exclusive=1;
    rd.write_en=0; rd.address=address; rd.size=size; rd.kind=kind; rd.id=id;
    repeat(n) rd.beats.push_back('x);
    forever begin
      op_t wr;
      attempts++; original.delete();
      window=new("exclusive_read"); window.budget=budget;
      window.operations.push_back(rd); window.attributes.push_back(attr);
      start_item(window); finish_item(window); history.push_back(window);
      status=window.status; if(status) return;
      wr=window.operations[0];
      if(wr.responses.size()!=n) begin status=5; return; end
      foreach(wr.responses[j]) if(wr.responses[j]!==2'b01) begin status=6; return; end
      wr.write_en=1; wr.responses.delete(); wr.r_user.delete();
      wr.ar_user='0; wr.aw_user=AWUW?aw_user:'0; wr.w_user=w_user;
      for(int j=0;j<n;j++) begin
        logic [DW/8-1:0] lanes;
        int lane;
        lanes='0; lane=(address+j*width)%(DW/8);
        for(int k=0;k<width;k++) begin
          int index;
          index=j*width+k;
          original.push_back(wr.beats[j][8*(lane+k)+:8]);
          lanes[lane+k]=enabled.size()?enabled[index]:1;
        end
        wr.strobes.push_back(lanes);
      end
      foreach(original[i]) begin
        int lane;
        lane=(address+i)%(DW/8);
        if(wr.strobes[i/width][lane])
          wr.beats[i/width][8*lane+:8]=updated_byte(i,original[i]);
      end
      window=new("exclusive_write"); window.budget=budget;
      window.operations.push_back(wr); window.attributes.push_back(attr);
      start_item(window); finish_item(window); history.push_back(window);
      status=window.status; if(status) return;
      if(window.operations[0].responses.size()!=1) begin status=5; return; end
      if(window.operations[0].responses[0]===2'b01) return;
      if(attempts>retries) begin status=7; return; end
    end
  endtask
endclass

class axi_wide_driver #(int AW=40,DW=128,IW=8,AWUW=0,WUW=0,BUW=0,ARUW=0,RUW=0) extends uvm_driver #(axi_wide_item #(AW,DW,IW,AWUW,WUW,BUW,ARUW,RUW));
  typedef axi_wide_driver #(AW,DW,IW,AWUW,WUW,BUW,ARUW,RUW) self_t;
  typedef virtual axi_wide_if #(AW,DW,IW,AWUW,WUW,BUW,ARUW,RUW) vif_t;
  `uvm_component_param_utils(self_t)
  vif_t vif;
  function new(string name,uvm_component parent);
    super.new(name,parent);
  endfunction
  task run_phase(uvm_phase phase);
    vif.idle();
    forever begin
      seq_item_port.get_next_item(req);
      req.started=$time;
      vif.issue_window_with_attributes(req.operations,req.attributes,req.budget,req.status,
                                       req.timing,req.dependencies,req.success_dependencies);
      req.skipped_operations=vif.skipped_operations;
      req.finished=$time;
      seq_item_port.item_done();
    end
  endtask
endclass

class axi_wide_source #(int AW=40,DW=128,IW=8,AWUW=0,WUW=0,BUW=0,ARUW=0,RUW=0) extends uvm_agent;
  typedef axi_wide_source #(AW,DW,IW,AWUW,WUW,BUW,ARUW,RUW) self_t;
  typedef virtual axi_wide_if #(AW,DW,IW,AWUW,WUW,BUW,ARUW,RUW) vif_t;
  typedef axi_wide_driver #(AW,DW,IW,AWUW,WUW,BUW,ARUW,RUW) driver_t;
  typedef uvm_sequencer #(axi_wide_item #(AW,DW,IW,AWUW,WUW,BUW,ARUW,RUW)) sequencer_t;
  `uvm_component_param_utils(self_t)
  driver_t driver;
  sequencer_t sequencer;
  function new(string name,uvm_component parent);
    super.new(name,parent);
  endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if(get_is_active()!=UVM_ACTIVE) return;
    driver=driver_t::type_id::create("driver",this);
    sequencer=sequencer_t::type_id::create("sequencer",this);
    if(!uvm_config_db #(vif_t)::get(this,"","vif",driver.vif) || driver.vif==null)
      `uvm_fatal("VIF","Missing typed source interface")
  endfunction
  function void connect_phase(uvm_phase phase);
    super.connect_phase(phase);
    if(driver!=null) driver.seq_item_port.connect(sequencer.seq_item_export);
  endfunction
endclass

class axi_wide_notice #(int AW=40,DW=128,IW=8,AWUW=0,WUW=0,BUW=0,ARUW=0,RUW=0) extends uvm_object;
  typedef axi_wide_notice #(AW,DW,IW,AWUW,WUW,BUW,ARUW,RUW) self_t;
  typedef axi_bus_types_pkg::geometry #(AW,DW,IW,AWUW,WUW,BUW,ARUW,RUW) types_t;
  typedef types_t::request_t captured_t;
  `uvm_object_param_utils(self_t)
  captured_t value;
  function new(string name="axi_wide_notice");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    self_t src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Incompatible request type")
    super.do_copy(rhs);
    value=src.value;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    self_t other;
    if(!$cast(other,rhs) || other==null) return 0;
    return value===other.value;
  endfunction
endclass

class axi_wide_target #(int AW=40,DW=128,IW=8,AWUW=0,WUW=0,BUW=0,ARUW=0,RUW=0) extends uvm_component;
  typedef axi_wide_target #(AW,DW,IW,AWUW,WUW,BUW,ARUW,RUW) self_t;
  typedef virtual axi_wide_if #(AW,DW,IW,AWUW,WUW,BUW,ARUW,RUW) vif_t;
  typedef axi_wide_notice #(AW,DW,IW,AWUW,WUW,BUW,ARUW,RUW) notice_t;
  typedef axi_bus_types_pkg::geometry #(AW,DW,IW,AWUW,WUW,BUW,ARUW,RUW) types_t;
  typedef types_t::reply_t reply_t;
  `uvm_component_param_utils(self_t)
  vif_t vif;
  uvm_analysis_port #(notice_t) observed;
  protected notice_t issued[longint unsigned];
  function new(string name,uvm_component parent);
    super.new(name,parent);
    observed=new("observed",this);
  endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if(!uvm_config_db #(vif_t)::get(this,"","vif",vif) || vif==null)
      `uvm_fatal("VIF","Missing typed target interface")
  endfunction
  function bit reply_to(input notice_t request,input reply_t response);
    longint unsigned ticket;
    if(request==null || vif.rst_n!==1) return 0;
    ticket=request.value.ticket;
    if(!issued.exists(ticket) || issued[ticket]!=request) return 0;
    response.ticket=ticket;
    if(!vif.pending.try_put(response)) return 0;
    issued.delete(ticket);
    return 1;
  endfunction
  task run_phase(uvm_phase phase);
    fork
      vif.target();
      forever begin
        notice_t message;
        message=notice_t::type_id::create("request");
        vif.captured.get(message.value);
        if(vif.rst_n===1) begin
          issued[message.value.ticket]=message;
          observed.write(message);
        end
      end
      forever begin
        @(negedge vif.rst_n);
        issued.delete();
      end
    join
  endtask
endclass

class axi_reg_sample extends uvm_sequence_item;
  `uvm_object_utils(axi_reg_sample)
  uvm_reg_bus_op operation;
  function new(string name="axi_reg_sample");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    axi_reg_sample src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected map sample")
    super.do_copy(rhs); operation=src.operation;
  endfunction
endclass

// Register-map bytes occupy the low bits of rw.data and rw.byte_en.
// Translate them to physical bus lanes before giving ownership to the driver.
class axi_wide_reg_adapter #(int AW=40,DW=128,IW=8,MAP_BYTES=(DW>64?8:DW/8),AWUW=0,WUW=0,BUW=0,ARUW=0,RUW=0) extends uvm_reg_adapter;
  typedef axi_wide_reg_adapter #(AW,DW,IW,MAP_BYTES,AWUW,WUW,BUW,ARUW,RUW) self_t;
  typedef axi_wide_item #(AW,DW,IW,AWUW,WUW,BUW,ARUW,RUW) item_t;
  `uvm_object_param_utils(self_t)
  localparam int B=DW/8,SIZE=$clog2(MAP_BYTES);
  int unsigned budget=200000;
  bit [IW-1:0] id;
  logic [(AWUW>0?AWUW:1)-1:0] aw_user='0;
  logic [(ARUW>0?ARUW:1)-1:0] ar_user='0;
  logic [(WUW>0?WUW:1)-1:0] w_user='0;
  item_t::attributes_t attributes='0;
  function new(string name="axi_wide_reg_adapter");
    super.new(name);
    supports_byte_enable=1; provides_responses=0;
    if(MAP_BYTES<1 || MAP_BYTES>B || (MAP_BYTES&(MAP_BYTES-1)) ||
       MAP_BYTES*8>$bits(uvm_reg_data_t) || AW<SIZE)
      `uvm_fatal("RAL_WIDTH","Invalid register map width")
  endfunction

  virtual function uvm_sequence_item reg2bus(const ref uvm_reg_bus_op rw);
    item_t q;
    item_t::operation_t op;
    int lane;
    bit wr;
    logic [DW-1:0] value;
    logic [B-1:0] mask;
    if((rw.addr>>AW)!=0 || rw.addr%MAP_BYTES || rw.n_bits>MAP_BYTES*8 || !budget) begin
      `uvm_fatal("RAL_MAP","Check map alignment, address range, data width and cycle budget")
      return null;
    end
    q=item_t::type_id::create("reg_access"); q.budget=budget;
    lane=rw.addr%B; wr=rw.kind inside {UVM_WRITE,UVM_BURST_WRITE}; mask='0; value='0;
    for(int i=0;i<MAP_BYTES;i++) begin
      mask[lane+i]=!wr || rw.byte_en[i];
      if(wr && mask[lane+i]) value[8*(lane+i)+:8]=rw.data[8*i+:8];
    end
    if(!mask) begin
      `uvm_fatal("RAL_MASK","No enabled lane in register write")
      return null;
    end
    if(attributes.exclusive) begin
      `uvm_fatal("AXI_RAL","Exclusive operations require the reservation sequence")
      return null;
    end
    op.address=rw.addr; op.write_en=wr; op.id=id; op.kind=1; op.size=SIZE;
    op.beats.push_back(value);
    if(wr) begin
      op.strobes.push_back(mask);
      if(AWUW) op.aw_user=aw_user;
      if(WUW) op.w_user.push_back(w_user);
    end else if(ARUW) op.ar_user=ar_user;
    q.operations.push_back(op); q.attributes.push_back(attributes);
    return q;
  endfunction

  virtual function void bus2reg(uvm_sequence_item bus_item,ref uvm_reg_bus_op rw);
    item_t q;
    item_t::operation_t op;
    bit wr,ok;
    int lane;
    logic [DW-1:0] value;
    logic [B-1:0] mask;
    axi_reg_sample sample_item;
    if($cast(sample_item,bus_item) && sample_item!=null) begin
      rw=sample_item.operation;
      if(rw.n_bits!=8*MAP_BYTES || rw.addr%MAP_BYTES) rw.status=UVM_NOT_OK;
      return;
    end
    rw.status=UVM_NOT_OK; rw.data='0; rw.byte_en='0;
    if(!$cast(q,bus_item) || q==null) begin
      `uvm_error("RAL_ITEM","Unexpected register bus transaction")
      return;
    end
    mask='0; value='0; ok=0;
    if(q.operations.size()!=1) return;
    op=q.operations[0];
    if(op.beats.size()!=1 || op.size!=SIZE || op.kind!=1 ||
       (op.write_en && op.strobes.size()!=1)) return;
    rw.addr=op.address; wr=op.write_en; value=op.beats[0];
    if(wr) mask=op.strobes[0];
    ok=op.responses.size()==1 && op.responses[0]===2'b00;
    if(rw.addr%MAP_BYTES) return;
    lane=rw.addr%B; rw.n_bits=8*MAP_BYTES; rw.kind=wr?UVM_WRITE:UVM_READ;
    if(q.status!=0 || !ok || (wr && $isunknown(mask))) return;
    rw.status=UVM_IS_OK;
    for(int i=0;i<MAP_BYTES;i++) begin
      rw.byte_en[i]=!wr || mask[lane+i];
      if(rw.byte_en[i]) begin
        rw.data[8*i+:8]=value[8*(lane+i)+:8];
        if($isunknown(value[8*(lane+i)+:8])) rw.status=UVM_HAS_X;
      end
    end
  endfunction
endclass

class axi_wide_transfer #(int AW=40,DW=128,IW=8,AWUW=0,WUW=0,BUW=0,ARUW=0,RUW=0) extends uvm_sequence_item;
  typedef axi_wide_transfer #(AW,DW,IW,AWUW,WUW,BUW,ARUW,RUW) self_t;
  typedef axi_bus_types_pkg::geometry #(AW,DW,IW,AWUW,WUW,BUW,ARUW,RUW) types_t;
  `uvm_object_param_utils(self_t)
  types_t::operation_t op;
  types_t::attributes_t attributes;
  logic [AW-1:0] addresses[$];
  logic [DW/8-1:0] lanes[$];
  logic last[$];
  bit [4:0] user_fault;
  bit malformed,aborted,expired,orphan;
  longint unsigned started,finished;
  function new(string name="axi_wide_transfer");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    self_t src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected wide AXI transfer")
    super.do_copy(rhs);
    op=src.op; attributes=src.attributes; addresses=src.addresses; lanes=src.lanes;
    last=src.last; malformed=src.malformed; aborted=src.aborted; expired=src.expired;
    user_fault=src.user_fault;
    orphan=src.orphan; started=src.started; finished=src.finished;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    self_t x;
    if(!$cast(x,rhs) || x==null) return 0;
    return x.user_fault==user_fault && x.op===op && x.attributes===attributes && x.addresses===addresses &&
           x.lanes===lanes && x.last===last && x.malformed==malformed &&
           x.aborted==aborted && x.expired==expired && x.orphan==orphan;
  endfunction
endclass

class axi_wide_monitor #(int AW=40,DW=128,IW=8,AWUW=0,WUW=0,BUW=0,ARUW=0,RUW=0) extends uvm_monitor;
  typedef axi_wide_monitor #(AW,DW,IW,AWUW,WUW,BUW,ARUW,RUW) self_t;
  typedef axi_wide_transfer #(AW,DW,IW,AWUW,WUW,BUW,ARUW,RUW) transfer_t;
  typedef virtual axi_wide_if #(AW,DW,IW,AWUW,WUW,BUW,ARUW,RUW) vif_t;
  typedef bit [IW-1:0] id_t;
  typedef transfer_t queue_t[$];
  typedef struct packed {
    logic [DW-1:0] data;
    logic [DW/8-1:0] strb;
    logic last;
    logic [(WUW>0?WUW:1)-1:0] user_bits;
    bit bad_user;
    longint unsigned tick;
  } w_t;
  `uvm_component_param_utils(self_t)
  vif_t vif;
  uvm_analysis_port #(transfer_t) transfers;
  uvm_analysis_port #(int unsigned) outstanding_ap;
  int unsigned decode_limit=200000;
  protected queue_t aw,reads[id_t],writes[id_t];
  protected w_t early[$];
  protected longint unsigned tick;
  protected int unsigned pending;
  bit waiting_for_reset;
  // From bit 0 to bit 4: AW, W, B, AR, R.
  bit reject_unknown_user;
  longint unsigned unstable_user[5],withdrawn_user[5];
  protected bit [4:0] stalled,bad_user;
  protected logic [(AWUW>0?AWUW:1)-1:0] held_aw;
  protected logic [(WUW>0?WUW:1)-1:0] held_w;
  protected logic [(BUW>0?BUW:1)-1:0] held_b;
  protected logic [(ARUW>0?ARUW:1)-1:0] held_ar;
  protected logic [(RUW>0?RUW:1)-1:0] held_r;
  protected function void sample_users();
    if(AWUW) begin
      if(!stalled[0]) bad_user[0]=0;
      if(vif.passive.awvalid===1) begin
        if(stalled[0] && held_aw!==vif.passive.awuser) begin
          unstable_user[0]++; bad_user[0]=1;
        end
        if(reject_unknown_user && $isunknown(vif.passive.awuser)) bad_user[0]=1;
        held_aw=vif.passive.awuser;
        stalled[0]=vif.passive.awready!==1;
      end else begin
        if(stalled[0]) withdrawn_user[0]++;
        stalled[0]=0;
      end
    end
    if(WUW) begin
      if(!stalled[1]) bad_user[1]=0;
      if(vif.passive.wvalid===1) begin
        if(stalled[1] && held_w!==vif.passive.wuser) begin
          unstable_user[1]++; bad_user[1]=1;
        end
        if(reject_unknown_user && $isunknown(vif.passive.wuser)) bad_user[1]=1;
        held_w=vif.passive.wuser;
        stalled[1]=vif.passive.wready!==1;
      end else begin
        if(stalled[1]) withdrawn_user[1]++;
        stalled[1]=0;
      end
    end
    if(BUW) begin
      if(!stalled[2]) bad_user[2]=0;
      if(vif.passive.bvalid===1) begin
        if(stalled[2] && held_b!==vif.passive.buser) begin
          unstable_user[2]++; bad_user[2]=1;
        end
        if(reject_unknown_user && $isunknown(vif.passive.buser)) bad_user[2]=1;
        held_b=vif.passive.buser;
        stalled[2]=vif.passive.bready!==1;
      end else begin
        if(stalled[2]) withdrawn_user[2]++;
        stalled[2]=0;
      end
    end
    if(ARUW) begin
      if(!stalled[3]) bad_user[3]=0;
      if(vif.passive.arvalid===1) begin
        if(stalled[3] && held_ar!==vif.passive.aruser) begin
          unstable_user[3]++; bad_user[3]=1;
        end
        if(reject_unknown_user && $isunknown(vif.passive.aruser)) bad_user[3]=1;
        held_ar=vif.passive.aruser;
        stalled[3]=vif.passive.arready!==1;
      end else begin
        if(stalled[3]) withdrawn_user[3]++;
        stalled[3]=0;
      end
    end
    if(RUW) begin
      if(!stalled[4]) bad_user[4]=0;
      if(vif.passive.rvalid===1) begin
        if(stalled[4] && held_r!==vif.passive.ruser) begin
          unstable_user[4]++; bad_user[4]=1;
        end
        if(reject_unknown_user && $isunknown(vif.passive.ruser)) bad_user[4]=1;
        held_r=vif.passive.ruser;
        stalled[4]=vif.passive.rready!==1;
      end else begin
        if(stalled[4]) withdrawn_user[4]++;
        stalled[4]=0;
      end
    end
  endfunction


  function new(string name,uvm_component parent);
    super.new(name,parent);
    transfers=new("transfers",this);
    outstanding_ap=new("outstanding_ap",this);
  endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if(vif==null) void'(uvm_config_db #(vif_t)::get(this,"","vif",vif));
    if(vif==null)
      `uvm_fatal("VIF","Missing wide AXI monitor interface")
    void'(uvm_config_db #(int unsigned)::get(this,"","decode_limit",decode_limit));
  endfunction
  protected function void publish(transfer_t tr);
    tr.finished=tick;
    transfers.write(tr);
  endfunction
  protected function void address_phase(bit wr);
    transfer_t tr=new();
    int n,width,span;
    bit [64:0] aligned,base_addr,cursor;
    tr.started=tick; tr.op.write_en=wr;
    if(wr) begin
      if(AWUW) tr.op.aw_user=vif.passive.awuser;
      tr.op.address=vif.passive.awaddr; tr.op.id=vif.passive.awid;
      tr.op.kind=vif.passive.awburst; tr.op.size=vif.passive.awsize;
      tr.attributes={vif.passive.awprot,vif.passive.awcache,vif.passive.awqos,
                     vif.passive.awregion,vif.passive.awlock};
      n=1+int'(vif.passive.awlen);
      tr.malformed=$isunknown({vif.passive.awaddr,vif.passive.awid,vif.passive.awburst,
        vif.passive.awsize,vif.passive.awlen,vif.passive.awlock});
    end else begin
      if(ARUW) tr.op.ar_user=vif.passive.aruser;
      tr.op.address=vif.passive.araddr; tr.op.id=vif.passive.arid;
      tr.op.kind=vif.passive.arburst; tr.op.size=vif.passive.arsize;
      tr.attributes={vif.passive.arprot,vif.passive.arcache,vif.passive.arqos,
                     vif.passive.arregion,vif.passive.arlock};
      n=1+int'(vif.passive.arlen);
      tr.malformed=$isunknown({vif.passive.araddr,vif.passive.arid,vif.passive.arburst,
        vif.passive.arsize,vif.passive.arlen,vif.passive.arlock});
    end
    tr.user_fault[wr?0:3]=bad_user[wr?0:3];
    tr.malformed|=$isunknown(tr.attributes) || |tr.user_fault;
    repeat(n) tr.op.beats.push_back('x);
    tr.malformed|=!vif.legal_operation(tr.op) ||
                   (tr.attributes.exclusive && !vif.legal_exclusive(tr.op));
    width=1<<tr.op.size; span=n*width;
    aligned=tr.op.address-tr.op.address%width;
    base_addr=aligned-aligned%span;
    for(int i=0;i<n;i++) begin
      cursor=tr.op.address;
      if(tr.op.kind==1 && i) cursor=aligned+i*width;
      if(tr.op.kind==2) cursor=base_addr+(aligned-base_addr+i*width)%span;
      tr.addresses.push_back(cursor[AW-1:0]);
      tr.lanes.push_back(vif.operation_lanes(tr.op,i));
    end
    if(wr) aw.push_back(tr); else reads[tr.op.id].push_back(tr);
  endfunction
  protected function void join_data();
    while(aw.size() && early.size()) begin
      transfer_t tr=aw[0];
      w_t w=early.pop_front();
      int j=tr.last.size();
      if(w.tick<tr.started) tr.started=w.tick;
      tr.user_fault[1]|=w.bad_user;
      tr.malformed|=w.bad_user;
      if(WUW) tr.op.w_user.push_back(w.user_bits);
      tr.op.beats[j]=w.data; tr.op.strobes.push_back(w.strb); tr.last.push_back(w.last);
      tr.malformed|=w.last!==(j+1==tr.op.beats.size()) ||
                    $isunknown(w.strb) || (w.strb&~tr.lanes[j])!==0;
      if(w.last===1 || j+1==tr.op.beats.size()) begin
        void'(aw.pop_front());
        writes[tr.op.id].push_back(tr);
      end
    end
  endfunction
  protected function void response_phase(bit wr);
    transfer_t tr;
    logic [IW-1:0] id;
    logic [1:0] code;
    int j;
    id=wr?vif.passive.bid:vif.passive.rid;
    code=wr?vif.passive.bresp:vif.passive.rresp;
    if(!$isunknown(id)) begin
      if(wr && writes.exists(id)) begin
        tr=writes[id].pop_front();
        if(!writes[id].size()) writes.delete(id);
      end else if(!wr && reads.exists(id)) tr=reads[id][0];
    end
    if(tr==null) begin
      tr=new(); tr.started=tick; tr.orphan=1; tr.malformed=1;
      tr.user_fault[wr?2:4]=bad_user[wr?2:4];
      tr.op.write_en=wr; tr.op.id=id;
      if(!wr) begin tr.op.beats.push_back(vif.passive.rdata); tr.last.push_back(vif.passive.rlast); end
      if(wr && BUW) tr.op.b_user=vif.passive.buser;
      if(!wr && RUW) tr.op.r_user.push_back(vif.passive.ruser);
      tr.op.responses.push_back(code); publish(tr); return;
    end
    if(wr && BUW) tr.op.b_user=vif.passive.buser;
    if(!wr && RUW) tr.op.r_user.push_back(vif.passive.ruser);
    tr.user_fault[wr?2:4]|=bad_user[wr?2:4];
    tr.malformed|=|tr.user_fault;
    tr.op.responses.push_back(code);
    tr.malformed|=$isunknown(code) || (code==1 && !tr.attributes.exclusive);
    if(!wr) begin
      j=tr.last.size(); tr.op.beats[j]=vif.passive.rdata;
      tr.last.push_back(vif.passive.rlast);
      tr.malformed|=vif.passive.rlast!==(j+1==tr.op.beats.size());
      if(vif.passive.rlast!==1 && j+1<tr.op.beats.size()) return;
      void'(reads[id].pop_front());
      if(!reads[id].size()) reads.delete(id);
    end
    publish(tr);
  endfunction
  protected function void discard_pending(bit reset);
    queue_t abandoned;
    abandoned=aw; aw.delete();
    foreach(reads[id]) for(int j=0;j<reads[id].size();j++) abandoned.push_back(reads[id][j]);
    foreach(writes[id]) for(int j=0;j<writes[id].size();j++) abandoned.push_back(writes[id][j]);
    reads.delete(); writes.delete();
    foreach(early[i]) begin
      transfer_t tr=new();
      tr.started=early[i].tick; tr.op.write_en=1; tr.orphan=1;
      tr.user_fault[1]=early[i].bad_user; tr.malformed=early[i].bad_user;
      if(WUW) tr.op.w_user.push_back(early[i].user_bits);
      tr.op.beats.push_back(early[i].data); tr.op.strobes.push_back(early[i].strb);
      tr.last.push_back(early[i].last); abandoned.push_back(tr);
    end
    early.delete();
    foreach(abandoned[i]) begin
      abandoned[i].aborted=reset; abandoned[i].expired=!reset;
      abandoned[i].malformed|=!reset; publish(abandoned[i]);
    end
  endfunction
  protected function int unsigned count_open();
    int unsigned total;
    total=early.size()+aw.size();
    foreach(reads[id]) total+=reads[id].size();
    foreach(writes[id]) total+=writes[id].size();
    return total;
  endfunction
  protected function bit timeout_due();
    if(!decode_limit) return 0;
    if(early.size() && tick-early[0].tick>=decode_limit) return 1;
    if(aw.size() && tick-aw[0].started>=decode_limit) return 1;
    foreach(reads[id]) if(tick-reads[id][0].started>=decode_limit) return 1;
    foreach(writes[id]) if(tick-writes[id][0].started>=decode_limit) return 1;
    return 0;
  endfunction
  task run_phase(uvm_phase phase);
    int unsigned now_open;
    w_t w;
    forever begin
      @(vif.passive); tick++;
      if(vif.passive.rst_n!==1) begin
        stalled=0; bad_user=0;
        discard_pending(1); waiting_for_reset=0;
      end else if(!waiting_for_reset) begin
        sample_users();
        // Responses belong to earlier cycles even if an ID is reused now.
        if(vif.passive.bvalid===1 && vif.passive.bready===1) response_phase(1);
        if(vif.passive.rvalid===1 && vif.passive.rready===1) response_phase(0);
        if(vif.passive.awvalid===1 && vif.passive.awready===1) address_phase(1);
        if(vif.passive.arvalid===1 && vif.passive.arready===1) address_phase(0);
        if(vif.passive.wvalid===1 && vif.passive.wready===1) begin
          w={vif.passive.wdata,vif.passive.wstrb,vif.passive.wlast,vif.passive.wuser,bad_user[1],tick};
          early.push_back(w);
        end
        join_data();
        if(timeout_due()) begin
          waiting_for_reset=1;
          discard_pending(0);
        end
      end
      now_open=count_open();
      if(now_open && !pending) phase.raise_objection(this);
      if(now_open!=pending) outstanding_ap.write(now_open);
      if(!now_open && pending) phase.drop_objection(this);
      pending=now_open;
    end
  endtask
endclass

// Bridge completed bus observations to the standard UVM register predictor.
// Keep the original transfer on the monitor port for protocol consumers.
class axi_wide_reg_feed #(int AW=40,DW=128,IW=8,MAP_BYTES=(DW>64?8:DW/8),AWUW=0,WUW=0,BUW=0,ARUW=0,RUW=0)
    extends uvm_subscriber #(axi_wide_transfer #(AW,DW,IW,AWUW,WUW,BUW,ARUW,RUW));
  typedef axi_wide_reg_feed #(AW,DW,IW,MAP_BYTES,AWUW,WUW,BUW,ARUW,RUW) self_t;
  typedef axi_wide_transfer #(AW,DW,IW,AWUW,WUW,BUW,ARUW,RUW) observation_t;
  `uvm_component_param_utils(self_t)
  localparam int B=DW/8;
  uvm_analysis_port #(axi_reg_sample) accesses;
  longint unsigned rejected,published,partial;
  bit full_words_only=0;
  function new(string name,uvm_component parent);
    super.new(name,parent);
    accesses=new("accesses",this);
    if(MAP_BYTES<1 || MAP_BYTES>B || (MAP_BYTES&(MAP_BYTES-1)) ||
       MAP_BYTES*8>$bits(uvm_reg_data_t) || AW<$clog2(MAP_BYTES) || AW>$bits(uvm_reg_addr_t))
      `uvm_fatal("RAL_WIDTH","Invalid passive register map geometry")
  endfunction
  protected function void split_beat(logic wr,logic [AW-1:0] address,
      logic [DW-1:0] data,logic [B-1:0] lanes);
    if($isunknown({wr,address,lanes})) begin rejected++; return; end
    for(int offset=0;offset<B;offset+=MAP_BYTES) begin
      axi_reg_sample s;
      bit bad;
      if(!(lanes[offset+:MAP_BYTES])) continue;
      if(!(&lanes[offset+:MAP_BYTES])) begin
        partial++;
        if(full_words_only) begin rejected++; continue; end
      end
      s=new(); s.operation.addr=address-address%B+offset;
      s.operation.kind=wr?UVM_WRITE:UVM_READ;
      s.operation.n_bits=8*MAP_BYTES; s.operation.status=UVM_IS_OK;
      s.operation.byte_en='0; s.operation.data='0;
      bad=0;
      for(int j=0;j<MAP_BYTES;j++) if(lanes[offset+j]) begin
        s.operation.byte_en[j]=1;
        bad|=$isunknown(data[8*(offset+j)+:8]);
        s.operation.data[8*j+:8]=data[8*(offset+j)+:8];
      end
      if(bad) begin rejected++; continue; end
      published++;
      accesses.write(s);
    end
  endfunction
  virtual function void write(observation_t t);
    observation_t tr=t;
    if(tr==null || tr.orphan || tr.aborted || tr.expired || tr.malformed) begin
      rejected++; return;
    end
    foreach(tr.addresses[i]) begin
      logic [1:0] response;
      logic [B-1:0] enabled;
      response=tr.op.responses[tr.op.write_en?0:i];
      if(response[1]!==0 || (tr.op.write_en && tr.attributes.exclusive && response!==1)) begin
        rejected++; continue;
      end
      enabled=tr.op.write_en?tr.op.strobes[i]:tr.lanes[i];
      split_beat(tr.op.write_en,tr.addresses[i],tr.op.beats[i],enabled);
    end
  endfunction
endclass
