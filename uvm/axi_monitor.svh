class axi_monitor extends uvm_monitor;
  `uvm_component_utils(axi_monitor)
  axi_cfg cfg;
  uvm_analysis_port #(axi_sample) samples;
  function new(string name,uvm_component parent);
    super.new(name,parent); samples=new("samples",this);
  endfunction
  task run_phase(uvm_phase phase);
    axi_sample pkt;
    forever begin
      @(cfg.vif.mon);
      if(cfg.vif.mon.rst_n!==1) continue;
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
      samples.write(pkt);
    end
  endtask
endclass
