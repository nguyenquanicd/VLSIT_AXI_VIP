class axi_driver extends uvm_driver #(axi_item);
  `uvm_component_utils(axi_driver)
  axi_cfg cfg;
  function new(string name,uvm_component parent); super.new(name,parent); endfunction
  task run_phase(uvm_phase phase);
    bit done;
    cfg.vif.idle();
    forever begin
      seq_item_port.get_next_item(req);
      done=0;
      req.status=0;
      req.responses.delete();
      fork
        begin
          do cfg.vif.tick(); while(cfg.vif.rst_n!==1);
          fork
            begin
              if(req.extended_mode)
                cfg.vif.transfer_block(req.exclusive, req.opt_addr, req.opt_write, req.opt_id, req.opt_size, req.opt_burst, req.opt_prot, req.opt_cache, req.opt_qos, req.opt_region,
                                       req.words,req.masks,req.responses,req.status);
              else cfg.vif.transfer(req.addr, req.data, req.write, req.result);
              done=1;
            end
            wait(cfg.vif.rst_n!==1);
          join_any
          disable fork;
        end
        repeat(cfg.max_cycles) cfg.vif.sample_edge();
      join_any
      disable fork;
      req.aborted=!done;
      if(!done) begin
        req.status=4;
        cfg.vif.idle();
        `uvm_error("ABORT","Reset or timeout during request")
      end
      seq_item_port.item_done();
    end
  endtask
endclass
