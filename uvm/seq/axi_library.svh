// SPDX-License-Identifier: Apache-2.0
class axi_block_seq extends uvm_sequence #(axi_item);
  `uvm_object_utils(axi_block_seq)
  axi_cfg cfg;
  axi_item last_item;
  rand int unsigned count;
  rand bit [31:0] payload[];
  constraint shape { payload.size()==count; }
  bit prepared;

  rand bit [31:0] address;
  rand bit [3:0] id,cache,qos,region;
  rand bit [2:0] prot;
  rand bit [1:0] size,burst;
  rand bit wr,exclusive;
  constraint legal {
    size<=2; burst<=2; count inside {[1:256]};
    (burst==0) -> count<=16;
    (burst==2) -> count inside {2,4,8,16};
    address % (1<<size)==0;
    (burst==1) -> (int'(address[11:0])+count*(1<<size)<=4096);
    exclusive -> (count inside {1,2,4,8,16} && address%(count*(1<<size))==0);
  }

  function new(string name="axi_block_seq");
    super.new(name);
  endfunction
  function void post_randomize();
    prepared=1;
  endfunction
  virtual function void configure_item(axi_item q);
    q.opt_addr=address; q.opt_id=id; q.opt_cache=cache; q.opt_qos=qos; q.opt_region=region;
    q.opt_prot=prot; q.opt_size=size; q.opt_burst=burst; q.opt_write=wr; q.exclusive=exclusive;
  endfunction
  virtual task body();
    axi_item q;
    if(!uvm_config_db #(axi_cfg)::get(get_sequencer(),"","cfg",cfg))
      `uvm_fatal("AXI_SEQ","Missing sequencer configuration")
    if(!prepared) begin
      if(!this.randomize()) `uvm_fatal("AXI_SEQ","Inconsistent constraints")
    end
    prepared=0;
    q=axi_item::type_id::create("block");
    start_item(q);
    q.extended_mode=1;
    foreach(payload[k]) q.words.push_back(payload[k]);
    configure_item(q);
    finish_item(q);
    last_item=q;
  endtask
endclass

class axi_read_seq extends axi_block_seq;
  `uvm_object_utils(axi_read_seq)
  constraint variant { wr==0; }
  function new(string name="axi_read_seq");
    super.new(name);
  endfunction
endclass

class axi_write_seq extends axi_block_seq;
  `uvm_object_utils(axi_write_seq)
  constraint variant { wr==1; }
  function new(string name="axi_write_seq");
    super.new(name);
  endfunction
endclass

class axi_fixed_seq extends axi_block_seq;
  `uvm_object_utils(axi_fixed_seq)
  constraint variant { burst==0; }
  function new(string name="axi_fixed_seq");
    super.new(name);
  endfunction
endclass

class axi_increment_seq extends axi_block_seq;
  `uvm_object_utils(axi_increment_seq)
  constraint variant { burst==1; }
  function new(string name="axi_increment_seq");
    super.new(name);
  endfunction
endclass

class axi_wrap_seq extends axi_block_seq;
  `uvm_object_utils(axi_wrap_seq)
  constraint variant { burst==2; }
  function new(string name="axi_wrap_seq");
    super.new(name);
  endfunction
endclass

class axi_exclusive_seq extends axi_block_seq;
  `uvm_object_utils(axi_exclusive_seq)
  constraint variant { exclusive==1; }
  function new(string name="axi_exclusive_seq");
    super.new(name);
  endfunction
endclass

class axi_page_end_seq extends axi_block_seq;
  `uvm_object_utils(axi_page_end_seq)
  constraint variant { burst==1; address[11:0]+count*(1<<size)==4096; }
  function new(string name="axi_page_end_seq");
    super.new(name);
  endfunction
endclass

class axi_window_seq extends uvm_sequence #(axi_item);
  `uvm_object_utils(axi_window_seq)
  axi_window_item last_item;
  bit prepared;
  rand int unsigned reads,writes;
  rand bit [31:0] ra[],wa[];
  logic [31:0] data[];
  rand int unsigned rl[],wl[];
  constraint shape {
    reads<=16; writes<=16; reads+writes>=1;
    ra.size()==reads; rl.size()==reads; wa.size()==writes; wl.size()==writes;
    foreach(ra[i]) {
      ra[i][1:0]==0; rl[i] inside {[1:256]};
      ra[i][11:0]+4*rl[i]<=4096;
    }
    foreach(wa[i]) {
      wa[i][1:0]==0; wl[i] inside {[1:256]};
      wa[i][11:0]+4*wl[i]<=4096;
    }
  }
  function new(string name="axi_window_seq");
    super.new(name);
  endfunction
  function void post_randomize();
    data=new[wl.sum()];
    foreach(data[i]) data[i]=$urandom;
    prepared=1;
  endfunction
  task body();
    if(!prepared) begin
      if(!this.randomize()) `uvm_fatal("WINDOW","Inconsistent window constraints")
    end
    prepared=0;
    last_item=axi_window_item::type_id::create("window");
    start_item(last_item);
    last_item.read_addresses=ra; last_item.write_addresses=wa;
    last_item.read_lengths=rl; last_item.write_lengths=wl;
    last_item.words=data;
    finish_item(last_item);
  endtask
endclass

class axi_error_seq extends uvm_sequence #(axi_item);
  `uvm_object_utils(axi_error_seq)
  axi_item last_item;
  function new(string name="axi_error_seq");
    super.new(name);
  endfunction
  virtual task body();
    last_item=axi_item::type_id::create("fault");
    start_item(last_item);
    last_item.inj=axi_item::RESERVED_BURST;
    last_item.exp_chk_id=axi_chk_pkg::FAULT_ID;
    finish_item(last_item);
  endtask
endclass
