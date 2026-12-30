// item_done releases the completed, reset-aborted or timed-out request.
class axi_driver extends uvm_driver #(axi_item);
  `uvm_component_utils(axi_driver)
  axi_cfg cfg;
  function new(string name,uvm_component parent); super.new(name,parent); endfunction
  virtual function void pre_drive(axi_item item);
  endfunction
  virtual function void post_drive(axi_item item);
  endfunction
  task run_phase(uvm_phase phase);
    axi_service_item service;
    bit done,reset_seen;
    axi_window_item batch;
    cfg.vif.idle();
    forever begin
      seq_item_port.get_next_item(req);
      done=0; reset_seen=0; req.started=$time; req.aborted=0;
      req.result='0;
      req.status=0;
      req.responses.delete();
      pre_drive(req);
      fork
        begin
          do cfg.vif.tick(); while(cfg.vif.rst_n!==1);
          fork
            begin
              if(req.inj!=axi_item::NO_FAULT) begin
                cfg.vif.idle();
                req.exp_chk_id=axi_chk_pkg::FAULT_ID;
                cfg.vif.awvalid=1; cfg.vif.awburst=3;
                cfg.vif.tick();
                cfg.vif.idle();
              end else if($cast(service,req)) service.execute(cfg.vif);
              else if($cast(batch,req)) drive_window(batch);
              else if(req.extended_mode)
                cfg.vif.transfer_block(req.exclusive, req.opt_addr, req.opt_write, req.opt_id, req.opt_size, req.opt_burst, req.opt_prot, req.opt_cache, req.opt_qos, req.opt_region,
                                       req.words,req.masks,req.responses,req.status);
              else cfg.vif.transfer(req.addr, req.data, req.write, req.result);
              done=1;
            end
            begin wait(cfg.vif.rst_n!==1); reset_seen=1; end
          join_any
          disable fork;
        end
        repeat(cfg.max_cycles) cfg.vif.sample_edge();
      join_any
      disable fork;
      req.finished=$time;
      req.aborted=!done;
      if(!done) req.completion=reset_seen?axi_item::ABORTED_BY_RESET:axi_item::TIMEOUT;
      else req.completion=req.status?axi_item::ERROR:axi_item::OK;
      if(!done) begin
        req.status=4;
        cfg.vif.idle();
        if(!reset_seen) `uvm_error("TIMEOUT","Transaction watchdog expired")
      end
      post_drive(req);
      seq_item_port.item_done();
    end
  endtask
  virtual task drive_window(axi_window_item q);
    cfg.vif.idle();
    q.read_data.delete(); q.read_codes.delete(); q.write_codes.delete();
    if(!q.read_addresses.size() && !q.write_addresses.size()) begin q.status=1; return; end
    fork
      if(q.read_addresses.size())
        cfg.vif.burst_window(0,q.read_addresses,q.read_lengths,q.read_data,q.read_codes);
      if(q.write_addresses.size())
        cfg.vif.burst_window(1,q.write_addresses,q.write_lengths,q.words,q.write_codes);
    join
    foreach(q.read_codes[i]) if(q.read_codes[i]!==0) q.status=2;
    foreach(q.write_codes[i]) if(q.write_codes[i]!==0) q.status=2;
  endtask
endclass
