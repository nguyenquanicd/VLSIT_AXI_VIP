class axi_item extends uvm_sequence_item;
  `uvm_object_utils(axi_item)
  rand bit [31:0] addr;
  rand bit [31:0] data;
  rand bit write;
  logic [31:0] result;
  typedef enum {NO_FAULT,RESERVED_BURST} injection_e;
  injection_e inj=NO_FAULT;
  string exp_chk_id;
  bit aborted;
  bit extended_mode;
  bit exclusive;
  logic [31:0] words[$], masks[$], responses[$];
  int unsigned status;
  int unsigned opt_addr = 0;
  int unsigned opt_write = 0;
  int unsigned opt_id = 0;
  int unsigned opt_size = 2;
  int unsigned opt_burst = 1;
  int unsigned opt_prot = 0;
  int unsigned opt_cache = 0;
  int unsigned opt_qos = 0;
  int unsigned opt_region = 0;
  typedef enum {OK,ERROR,ABORTED_BY_RESET,TIMEOUT} completion_e;
  completion_e completion;
  time started,finished;
  constraint legal_request { addr[1:0]==0; }
  virtual function void do_copy(uvm_object rhs);
    axi_item source;
    if(!$cast(source,rhs) || source==null) begin
      `uvm_fatal("COPY","Unexpected transaction type")
      return;
    end
    super.do_copy(rhs);
    inj=source.inj; exp_chk_id=source.exp_chk_id;
    addr=source.addr;
    data=source.data;
    write=source.write;
    result=source.result;
    aborted=source.aborted;
    extended_mode=source.extended_mode;
    exclusive=source.exclusive;
    words=source.words;
    masks=source.masks;
    responses=source.responses;
    status=source.status;
    opt_addr=source.opt_addr;
    opt_write=source.opt_write;
    opt_id=source.opt_id;
    opt_size=source.opt_size;
    opt_burst=source.opt_burst;
    opt_prot=source.opt_prot;
    opt_cache=source.opt_cache;
    opt_qos=source.opt_qos;
    opt_region=source.opt_region;
    completion=source.completion;
    started=source.started;
    finished=source.finished;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    axi_item other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(extended_mode!=other.extended_mode) return 0;
    if(extended_mode) begin
      if(exclusive!==other.exclusive) return 0;
      if(words!==other.words) return 0;
      if(masks!==other.masks) return 0;
      if(responses!==other.responses) return 0;
      if(opt_addr!==other.opt_addr) return 0;
      if(opt_write!==other.opt_write) return 0;
      if(opt_id!==other.opt_id) return 0;
      if(opt_size!==other.opt_size) return 0;
      if(opt_burst!==other.opt_burst) return 0;
      if(opt_prot!==other.opt_prot) return 0;
      if(opt_cache!==other.opt_cache) return 0;
      if(opt_qos!==other.opt_qos) return 0;
      if(opt_region!==other.opt_region) return 0;
    end else begin
      if(addr!==other.addr) return 0;
      if(data!==other.data) return 0;
      if(write!==other.write) return 0;
      if(result!==other.result) return 0;
    end
    return 1;
  endfunction
  virtual function string convert2string();
    string text; text="axi_item";
    text={text,$sformatf(" addr=%0h",addr)};
    text={text,$sformatf(" data=%0h",data)};
    text={text,$sformatf(" write=%0h",write)};
    text={text,$sformatf(" result=%0h",result)};
    text={text,$sformatf(" aborted=%0h",aborted)};
    text={text,$sformatf(" extended_mode=%0h",extended_mode)};
    text={text,$sformatf(" exclusive=%0h",exclusive)};
    foreach(words[i]) text={text,$sformatf(" words[%0d]=%0h",i,words[i])};
    foreach(masks[i]) text={text,$sformatf(" masks[%0d]=%0h",i,masks[i])};
    foreach(responses[i]) text={text,$sformatf(" responses[%0d]=%0h",i,responses[i])};
    text={text,$sformatf(" status=%0h",status)};
    text={text,$sformatf(" opt_addr=%0h",opt_addr)};
    text={text,$sformatf(" opt_write=%0h",opt_write)};
    text={text,$sformatf(" opt_id=%0h",opt_id)};
    text={text,$sformatf(" opt_size=%0h",opt_size)};
    text={text,$sformatf(" opt_burst=%0h",opt_burst)};
    text={text,$sformatf(" opt_prot=%0h",opt_prot)};
    text={text,$sformatf(" opt_cache=%0h",opt_cache)};
    text={text,$sformatf(" opt_qos=%0h",opt_qos)};
    text={text,$sformatf(" opt_region=%0h",opt_region)};
    text={text,$sformatf(" completion=%0h",completion)};
    text={text,$sformatf(" started=%0h",started)};
    text={text,$sformatf(" finished=%0h",finished)};
    return text;
  endfunction
  virtual function void do_record(uvm_recorder recorder);
    super.do_record(recorder);
    recorder.record_field("addr",addr,$bits(addr),UVM_HEX);
    recorder.record_field("data",data,$bits(data),UVM_HEX);
    recorder.record_field("write",write,$bits(write),UVM_HEX);
    recorder.record_field("result",result,$bits(result),UVM_HEX);
    recorder.record_field("aborted",aborted,$bits(aborted),UVM_HEX);
    recorder.record_field("extended_mode",extended_mode,$bits(extended_mode),UVM_HEX);
    recorder.record_field("exclusive",exclusive,$bits(exclusive),UVM_HEX);
    foreach(words[i]) recorder.record_field($sformatf("words[%0d]",i),words[i],$bits(words[i]),UVM_HEX);
    foreach(masks[i]) recorder.record_field($sformatf("masks[%0d]",i),masks[i],$bits(masks[i]),UVM_HEX);
    foreach(responses[i]) recorder.record_field($sformatf("responses[%0d]",i),responses[i],$bits(responses[i]),UVM_HEX);
    recorder.record_field("status",status,$bits(status),UVM_HEX);
    recorder.record_field("opt_addr",opt_addr,$bits(opt_addr),UVM_HEX);
    recorder.record_field("opt_write",opt_write,$bits(opt_write),UVM_HEX);
    recorder.record_field("opt_id",opt_id,$bits(opt_id),UVM_HEX);
    recorder.record_field("opt_size",opt_size,$bits(opt_size),UVM_HEX);
    recorder.record_field("opt_burst",opt_burst,$bits(opt_burst),UVM_HEX);
    recorder.record_field("opt_prot",opt_prot,$bits(opt_prot),UVM_HEX);
    recorder.record_field("opt_cache",opt_cache,$bits(opt_cache),UVM_HEX);
    recorder.record_field("opt_qos",opt_qos,$bits(opt_qos),UVM_HEX);
    recorder.record_field("opt_region",opt_region,$bits(opt_region),UVM_HEX);
    recorder.record_field("completion",completion,$bits(completion),UVM_HEX);
    recorder.record_field("started",started,$bits(started),UVM_HEX);
    recorder.record_field("finished",finished,$bits(finished),UVM_HEX);
  endfunction
  function new(string name="axi_item");
    super.new(name);
    addr=0; data=1; write=1;
  endfunction
endclass

class axi_sample extends uvm_sequence_item;
  `uvm_object_utils(axi_sample)
  logic [31:0] awaddr;
  logic awvalid;
  logic [7:0] awlen;
  logic [2:0] awsize;
  logic [1:0] awburst;
  logic [3:0] awid;
  logic wvalid;
  logic [31:0] wdata;
  logic [3:0] wstrb;
  logic wlast;
  logic bready;
  logic arvalid;
  logic [31:0] araddr;
  logic [7:0] arlen;
  logic [2:0] arsize;
  logic [1:0] arburst;
  logic [3:0] arid;
  logic rready;
  logic awready;
  logic wready;
  logic bvalid;
  logic [1:0] bresp;
  logic [3:0] bid;
  logic arready;
  logic rvalid;
  logic [31:0] rdata;
  logic [1:0] rresp;
  logic rlast;
  logic [3:0] rid;
  logic [2:0] awprot;
  logic [3:0] awcache;
  logic [3:0] awqos;
  logic [3:0] awregion;
  logic awlock;
  logic [2:0] arprot;
  logic [3:0] arcache;
  logic [3:0] arqos;
  logic [3:0] arregion;
  logic arlock;
  time stamp;
  function new(string name="axi_sample"); super.new(name); endfunction
endclass

class axi_window_item extends axi_item;
  `uvm_object_utils(axi_window_item)
  bit [31:0] read_addresses[$],write_addresses[$];
  int unsigned read_lengths[$],write_lengths[$];
  logic [31:0] read_data[$];
  logic [1:0] read_codes[$],write_codes[$];
  function new(string name="axi_window_item");
    super.new(name);
    extended_mode=1;
  endfunction
  virtual function void do_copy(uvm_object rhs);
    axi_window_item src;
    if(!$cast(src,rhs)) `uvm_fatal("WINDOW","Expected a window item")
    super.do_copy(rhs);
    read_addresses=src.read_addresses;
    write_addresses=src.write_addresses;
    read_lengths=src.read_lengths;
    write_lengths=src.write_lengths;
    read_data=src.read_data;
    read_codes=src.read_codes;
    write_codes=src.write_codes;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    axi_window_item other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(read_addresses!==other.read_addresses) return 0;
    if(write_addresses!==other.write_addresses) return 0;
    if(read_lengths!==other.read_lengths) return 0;
    if(write_lengths!==other.write_lengths) return 0;
    if(read_data!==other.read_data) return 0;
    if(read_codes!==other.read_codes) return 0;
    if(write_codes!==other.write_codes) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
endclass
