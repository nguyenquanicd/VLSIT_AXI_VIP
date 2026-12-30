// SPDX-License-Identifier: Apache-2.0
class axi_responder extends uvm_component;
  `uvm_component_utils(axi_responder)
  virtual axi_responder_if vif;
  uvm_analysis_port #(axi_responder_pkg::packet) observed;
  function new(string name,uvm_component parent);
    super.new(name,parent);
    observed=new("observed",this);
  endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if(!uvm_config_db #(virtual axi_responder_if)::get(this,"","vif",vif))
      `uvm_fatal("VIF","Missing axi_responder_if")
  endfunction
  task post(axi_responder_pkg::packet response);
    axi_responder_pkg::packet snapshot;
    if(response==null) `uvm_fatal("REPLY","Null policy packet")
    snapshot=new response;
    vif.replies.put(snapshot);
  endtask
  function bit reply_to(axi_responder_pkg::packet request,response);
    return vif.reply_to(request,response);
  endfunction
  task post_read(axi_responder_pkg::packet response);
    axi_responder_pkg::packet snapshot;
    if(response==null) `uvm_fatal("REPLY","Null read policy")
    snapshot=new response;
    vif.read_replies.put(snapshot);
  endtask
  task run_phase(uvm_phase phase);
    axi_responder_pkg::packet p;
    fork
      vif.serve();
      forever begin
        vif.requests.get(p);
        observed.write(p);
      end
    join
  endtask
endclass
