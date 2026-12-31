# AXI response scheduling and backpressure

Configure the wide interface before running traffic. The optional arbitration policy is a testbench choice. The manager can generate stalls independently of the responder settings.

## Response selection

Set prioritize_qos to rank eligible B responses by AWQOS and eligible R beats by ARQOS. Each channel selects at most one new response per falling edge. A higher known four-bit value wins. Unknown QoS ranks as zero. Equal scores retain pending queue order. The default leaves QoS ranking disabled.

Only the oldest outstanding operation for each ID and direction can compete. With allow_interleave clear, the first read grant retains the channel until its final handshake, including gaps. With interleaving enabled, a nonfinal accepted beat returns the remaining burst to the end of the pending queue. Stalled VALID holds its ID, data, USER, response and LAST where applicable. B and R grants can occur together. The exclusive reservation policy still observes actual handshakes.

qos_age_limit defaults to 16. After that many lost eligible arbitration opportunities, the waiting response ranks above every normal QoS value. Promoted candidates compete in queue order. Age restarts for each new read beat. A pending delay, earlier same-ID operation, retained read grant or busy output prevents aging. This threshold does not bound absolute latency. Zero selects strict priority and can starve a lower priority.

## Reply timing

Set delay_cycles on reply_t for the initial delay. The optional r_gaps queue specifies extra scheduling cycles to skip after each nonfinal R handshake. For example, a three-beat read with gaps 2 and 0 defers the second beat for two scheduling cycles and makes the last beat immediately eligible after the second transfer. Other IDs can use those opportunities when interleaving is enabled. Absent entries mean zero. Extra entries and gaps on writes have no effect. Include the new trailing queue when using positional reply_t assignment patterns. Named fields with defaults or ordinary field assignment avoid positional dependencies.

## Manager timing

issue_window and issue_window_with_attributes snapshot rready_pattern and bready_pattern at entry, including calls from the typed UVM wide driver. Each channel repeats its own pattern starting at index zero on the first falling edge. A pattern advances every cycle while that direction is outstanding, even before VALID. An empty pattern keeps READY high while expecting traffic. An all-zero pattern for a requested direction returns status 1 before starting the window. Increase the window timeout for stalls, gaps and dependencies. Single-operation helpers outside the wide window retain their original timing.

## Example

Supply a clock and reset. Call configure_link before starting link.target and answer concurrently. Use the existing wide source with multiple IDs and set qos on each attributes_t entry. The example uses [independent USER widths](user_channels.md). Use the typed target's reply_to instead of answer when the UVM target owns the mailbox.

~~~systemverilog
  logic clk,rst_n;
  axi_wide_if #(40,128,8,9,65,3,7,33) link(clk,rst_n);
  typedef axi_bus_types_pkg::geometry #(40,128,8,9,65,3,7,33) types_t;
  task automatic configure_link();
    link.prioritize_qos=1; link.qos_age_limit=8;
    link.allow_interleave=1;
    link.rready_pattern='{1,0,1,1};
    link.bready_pattern='{0,1,0};
  endtask
  task automatic answer();
    forever begin
      types_t::request_t req;
      types_t::reply_t rsp;
      link.captured.get(req);
      rsp.ticket=req.ticket;
      rsp.delay_cycles=2;
      if(req.op.write_en) rsp.b_user=3'h2;
      else foreach(req.op.beats[k]) begin
        rsp.data.push_back(k); rsp.r_user.push_back(req.op.id);
        if(k+1<req.op.beats.size()) rsp.r_gaps.push_back(k%3);
      end
      link.pending.put(rsp);
    end
  endtask
~~~

Runtime qualification remains deferred.

## Sparse beat faults

See [Inject sparse AXI response errors by active byte and beat index](beat_faults.md). Runtime qualification remains NOT_RUN.

## Manager launch timing

See [Schedule AXI address launches and W beat gaps independently](launch_timing.md). Runtime qualification remains NOT_RUN.
