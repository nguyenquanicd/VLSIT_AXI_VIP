// SPDX-License-Identifier: Apache-2.0
// Commands execute in the active driver under its reset and timeout policy.
virtual class axi_service_item extends axi_item;
  function new(string name="axi_service_item");
    super.new(name);
    extended_mode=1;
  endfunction
  pure virtual task execute(virtual axi_if bus);
endclass

class axi_service_seq #(type CMD=axi_item) extends uvm_sequence #(axi_item);
  typedef axi_service_seq #(CMD) self_t;
  `uvm_object_param_utils(self_t)
  CMD command;
  function new(string name="axi_service_seq");
    super.new(name);
    command=CMD::type_id::create("command");
  endfunction
  virtual task body();
    if(command==null) `uvm_fatal("SERVICE","Missing command")
    start_item(command);
    finish_item(command);
  endtask
endclass

class axi_byte_window_cmd extends axi_service_item;
  `uvm_object_utils(axi_byte_window_cmd)
  bit p_wr; // input
  logic [31:0] p_start_addr; // input
  logic [7:0] p_bytes[$]; // inout
  logic [1:0] p_codes[$]; // output
  function new(string name="axi_byte_window_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    axi_byte_window_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_wr=src.p_wr;
    p_start_addr=src.p_start_addr;
    p_bytes=src.p_bytes;
    p_codes=src.p_codes;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    axi_byte_window_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_wr!==other.p_wr) return 0;
    if(p_start_addr!==other.p_start_addr) return 0;
    if(p_bytes!==other.p_bytes) return 0;
    if(p_codes!==other.p_codes) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual axi_if bus);
    if($isunknown(p_start_addr) || !p_bytes.size() || 64'(p_start_addr)+p_bytes.size()>64'h100000000)
      begin status=1; return; end
    bus.byte_window(p_wr,
      p_start_addr,
      p_bytes,
      p_codes);
    foreach(p_codes[i]) if(p_codes[i]!==0) status=2;
  endtask
endclass
typedef axi_service_seq #(axi_byte_window_cmd) axi_byte_window_seq;

class axi_exact_bytes_cmd extends axi_service_item;
  `uvm_object_utils(axi_exact_bytes_cmd)
  bit p_wr; // input
  bit[31:0] p_address; // input
  logic[7:0] p_bytes[$]; // inout
  logic[1:0] p_codes[$]; // output
  function new(string name="axi_exact_bytes_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    axi_exact_bytes_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_wr=src.p_wr;
    p_address=src.p_address;
    p_bytes=src.p_bytes;
    p_codes=src.p_codes;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    axi_exact_bytes_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_wr!==other.p_wr) return 0;
    if(p_address!==other.p_address) return 0;
    if(p_bytes!==other.p_bytes) return 0;
    if(p_codes!==other.p_codes) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual axi_if bus);
    if($isunknown(p_address) || !p_bytes.size() || 64'(p_address)+p_bytes.size()>64'h100000000)
      begin status=1; return; end
    bus.exact_bytes(p_wr,
      p_address,
      p_bytes,
      p_codes);
    foreach(p_codes[i]) if(p_codes[i]!==0) status=2;
  endtask
endclass
typedef axi_service_seq #(axi_exact_bytes_cmd) axi_exact_bytes_seq;

// Keep a dependent series on one sequencer. Results are independent copies.
class axi_chain_seq extends uvm_sequence #(axi_item);
  `uvm_object_utils(axi_chain_seq)
  axi_item requests[$],results[$];
  bit stop_on_error=1;
  int first_error;
  function new(string name="axi_chain_seq");
    super.new(name);
  endfunction
  virtual function void prepare_step(int unsigned index_in_chain,axi_item q);
  endfunction
  virtual task body();
    axi_item q;
    first_error=-1;
    results.delete();
    foreach(requests[i]) if(requests[i]==null) `uvm_fatal("CHAIN","Null request")
    if(!requests.size()) return;
    lock();
    foreach(requests[i]) begin
      if(!$cast(q,requests[i].clone()) || q==null)
        `uvm_fatal("CHAIN","Clone failed")
      prepare_step(i,q);
      start_item(q);
      finish_item(q);
      results.push_back(q);
      if(q.completion!=axi_item::OK) begin
        if(first_error<0) first_error=i;
        if(stop_on_error || q.aborted) break;
      end
    end
    unlock();
  endtask
endclass
