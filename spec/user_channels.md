# Five optional AXI USER channels

The wide interface, geometry and typed UVM classes accept AWUW, WUW, BUW, ARUW and RUW in that order after the original parameters. The register adapter and passive register feed retain MAP_BYTES in position four. Match the full tuple on each connected component. Each USER width defaults to zero. Omitted fields have one-bit placeholders on the interface. Leave those pins off the external connection. The passive monitor ignores disabled channels.

| Wire | Source operation | Target request or reply |
| --- | --- | --- |
| AWUSER | aw_user | request.op.aw_user |
| WUSER | w_user per beat | request.op.w_user in W order |
| BUSER | b_user result | reply.b_user |
| ARUSER | ar_user | request.op.ar_user |
| RUSER | r_user results | reply.r_user per beat |

## Two independent bursts

~~~systemverilog
  import axi_vip_pkg::*;
  logic clk,rst_n;
  axi_wide_if #(40,128,8,9,65,3,7,33) link(clk,rst_n);
  typedef axi_bus_types_pkg::geometry #(40,128,8,9,65,3,7,33) types_t;
  axi_wide_source #(40,128,8,9,65,3,7,33) source;
  axi_wide_target #(40,128,8,9,65,3,7,33) target;
  axi_wide_monitor #(40,128,8,9,65,3,7,33) monitor;
  axi_wide_reg_adapter #(40,128,8,8,9,65,3,7,33) adapter;
  axi_wide_reg_feed #(40,128,8,8,9,65,3,7,33) feed;
  axi_wide_rmw_seq #(40,128,8,9,65,3,7,33) rmw;
  task automatic issue();
    types_t::operation_t wr,rd,ops[$];
    int status;
    wr.write_en=1; wr.address='h100; wr.id=3; wr.kind=1; wr.size=4;
    wr.beats='{128'h12,128'h34};
    wr.aw_user=9'h121; wr.w_user='{65'h1_00000000_00000003,65'h4};
    rd.address='h200; rd.id=7; rd.kind=1; rd.size=4;
    rd.beats='{0,0}; rd.ar_user=7'h53;
    ops.push_back(wr); ops.push_back(rd);
    link.issue_window(ops,2000,status);
    if(!status) $display("BUSER %h RUSER %p",ops[0].b_user,ops[1].r_user);
  endtask
  task automatic answer_one();
    types_t::request_t q;
    types_t::reply_t r;
    link.captured.get(q);
    r.ticket=q.ticket;
    if(q.op.write_en) r.b_user=3'h5;
    else foreach(q.op.beats[i]) begin
      r.data.push_back(i); r.r_user.push_back(33'h1_00000000+i);
    end
    link.pending.put(r);
  endtask
~~~

Supply clock and reset, initialize the manager with link.idle() and run issue after reset. For a direct target, run link.target() and loop over answer_one concurrently. Use a single owner on each side. The example declares UVM component handles to illustrate matching types. When using the UVM target, answer its observed notice through reply_to instead of consuming the same mailbox.

## Transfer rules

* Empty w_user means drive zero. Otherwise enable WUW and supply one entry per write beat. A nonempty queue on a read or an inconsistent count rejects the window before issue. For append_bytes set USER on each generated operation after splitting. The simpler burst helper drives zero USER fields.
* Missing reply entries drive zero. The queued target preserves WUSER before AW arrival and uses the reply ticket and beat index to select RUSER. The source associates BUSER by BID and RUSER by RID, including interleaved reads. Check status before consuming results. A timeout can leave partial queues.
* axi_wide_rmw_seq accepts ar_user, aw_user and w_user for repeated exclusive attempts. Its history retains returned USER fields. The active RAL adapter accepts scalar aw_user, ar_user and w_user settings for single-beat transfers. Passive register prediction uses the payload and response code. Subscribe to the original transfer for USER metadata.
* Added structure members can affect positional struct literals. Use named member assignments as in the example. The meaning of USER bits belongs to the integration.

## Passive observations

The monitor preserves four-state USER samples. user_fault bits zero through four correspond to AW, W, B, AR and R. A change during a stall through the acceptance edge marks the associated transfer malformed. Set reject_unknown_user to flag X/Z on enabled channels while valid. Unstable samples increment unstable_user per channel. Dropping VALID while stalled increments withdrawn_user without attaching a fault to an unrelated future transfer. Reset clears pending associations. Counters accumulate for the life of the monitor.

Static compilation only. Runtime qualification remains pending.

## Wide response timing

See [response scheduling](response_timing.md) for optional QoS arbitration, per-beat read gaps and independent BREADY and RREADY patterns.

## Explicit byte bursts

See [Pack and unpack masked AXI byte payloads for explicit burst types](explicit_bursts.md). Runtime qualification remains NOT_RUN.

## Manager launch timing

See [Schedule AXI address launches and W beat gaps independently](launch_timing.md). Runtime qualification remains NOT_RUN.
