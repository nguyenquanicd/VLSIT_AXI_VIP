# Success-dependent AXI operations

Use `success_dependencies` on a wide UVM item, or pass it as the final argument of `issue_window` or `issue_window_with_attributes`. Each pair contains the original predecessor and successor operation indices. The predecessor must precede the successor. The new list combines with ordinary ordering, overlap constraints, launch gaps and READY patterns.

A dependent write waits before both AW and W. A dependent read waits before AR. A required ordinary predecessor succeeds with OKAY, and an exclusive predecessor requires EXOKAY. Every read beat must have the expected response. An exclusive access returning ordinary OKAY retains its usual response semantics but cannot satisfy a success dependency.

If a required predecessor fails or is skipped, the successor is retired without pin activity and its original index appears in `skipped_operations`. Success dependencies propagate cancellation. Ordering-only dependencies treat a skipped operation as retired and may continue. A skipped result sets window status 2 unless a later transport failure takes precedence. Unrelated responses and completed data remain available.

The example gives the first three operations a chain of success dependencies. The final read waits for the third operation to retire and can run even when the third operation was skipped.


~~~systemverilog

  import axi_vip_pkg::*;
  task automatic example(axi_wide_source #(40,128,8) agent);
    axi_wide_seq #(40,128,8) seq=new();
    logic [7:0] payload[$];
    repeat(16) payload.push_back(8'h16);
    if(!seq.command.append_burst(0,40'h100,3,1,4,1,{},{})) return;
    if(!seq.command.append_burst(1,40'h280,4,1,4,1,payload,{})) return;
    if(!seq.command.append_burst(0,40'h500,5,1,4,1,{},{})) return;
    if(!seq.command.append_burst(0,40'h600,6,1,4,1,{},{})) return;
    seq.command.success_dependencies='{ '{0,1}, '{1,2} };
    seq.command.dependencies='{ '{2,3} };
    seq.start(agent.sequencer);
  endtask

~~~


Runtime qualification remains NOT_RUN.
