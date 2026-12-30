class axi_coverage extends uvm_subscriber #(axi_sample);
  `uvm_component_utils(axi_coverage)
  covergroup pin_cg with function sample(logic drive_bit, logic sense_bit);
    option.per_instance=1;
    drive_cp: coverpoint drive_bit;
    sense_cp: coverpoint sense_bit;
    pair: cross drive_cp,sense_cp;
  endgroup
  function new(string name,uvm_component parent);
    super.new(name,parent); pin_cg=new;
  endfunction
  function void write(axi_sample t);
    pin_cg.sample(t.awaddr[0],t.awready);
  endfunction
endclass

class axi_transfer_coverage extends uvm_subscriber #(axi_transfer);
  `uvm_component_utils(axi_transfer_coverage)
  typedef axi_transfer item_t;
  // COV-AXI-OUTCOME
  covergroup outcomes with function sample(bit aborted,bit malformed);
    option.per_instance=1;
    reset_abort: coverpoint aborted;
    invalid_frame: coverpoint malformed;
  endgroup
  // COV-AXI-MODES
  covergroup modes with function sample(item_t x,int unsigned n);
    option.per_instance=1;
    span: coverpoint n {
      bins zero={0}; bins single={1}; bins short_block={[2:4]};
      bins medium_block={[5:16]}; bins long_block={[17:$]};
    }
    cp_write_en: coverpoint x.write_en { option.auto_bin_max=16; }
    cp_burst: coverpoint x.burst{ bins fixed_size={0}; bins increment={1}; bins wrap_mode={2}; }
    cp_size: coverpoint x.size{ bins supported[]={0,1,2}; }
    cp_exclusive: coverpoint x.exclusive { option.auto_bin_max=16; }
    cp_id: coverpoint x.id { option.auto_bin_max=16; }
    by_length: cross cp_write_en,span;
    by_burst: cross cp_write_en,cp_burst;
    by_size: cross cp_write_en,cp_size;
    by_exclusive: cross cp_write_en,cp_exclusive;
    by_id: cross cp_write_en,cp_id;
  endgroup
  covergroup beats with function sample(logic [1:0] value);
    option.per_instance=1;
    response_code: coverpoint value { option.auto_bin_max=4; }
  endgroup
  function new(string name,uvm_component parent);
    super.new(name,parent);
    outcomes=new();
    modes=new();
    beats=new();
  endfunction
  virtual function void write(item_t t);
    outcomes.sample(t.aborted_by_reset,t.malformed);
    if(t.aborted_by_reset || t.malformed) return;
    modes.sample(t,t.words.size());
    foreach(t.responses[i]) beats.sample(t.responses[i]);
  endfunction
endclass
