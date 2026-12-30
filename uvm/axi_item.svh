class axi_item extends uvm_sequence_item;
  `uvm_object_utils(axi_item)
  rand bit [31:0] addr;
  rand bit [31:0] data;
  rand bit write;
  logic [31:0] result;
  bit aborted;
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
  time stamp;
  function new(string name="axi_sample"); super.new(name); endfunction
endclass
