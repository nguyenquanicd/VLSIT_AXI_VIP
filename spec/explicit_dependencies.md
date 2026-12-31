# Explicit operation ordering

Populate `dependencies` on the wide UVM item to order transfers within one window. Each entry holds the original operation indices of a predecessor and a successor. The predecessor must precede its successor in submission order. A direct caller can pass the queue to `issue_window` after status, or to `issue_window_with_attributes` after timing. An empty queue keeps the existing scheduler policy.

A successor waits to launch AW and W, or AR, until every predecessor retires at B or the final R handshake. Operations can span different addresses, IDs and directions. Explicit dependencies combine with the optional overlap policy, launch gaps and response backpressure. Per-channel operation order remains unchanged. For example, a blocked head operation can still hold later work on the same channel.

A response error still retires the predecessor and contributes to the existing window error status. Use separate commands when the application must inspect the returned data or response code before choosing whether to issue a dependent operation. Malformed dependency indices are rejected before pin activity.

The example orders a read, a write and another read across three disjoint regions and applies separate launch gaps.


~~~systemverilog

  import axi_vip_pkg::*;
  task automatic example(axi_wide_source #(40,128,8) agent);
    axi_wide_seq #(40,128,8) seq=new();
    logic [7:0] payload[$];
    repeat(16) payload.push_back(8'h7c);
    if(!seq.command.append_burst(0,40'h100,3,1,4,1,{},{})) return;
    if(!seq.command.append_burst(1,40'h280,4,1,4,1,payload,{})) return;
    if(!seq.command.append_burst(0,40'h500,5,1,4,1,{},{})) return;
    seq.command.dependencies='{ '{0,1}, '{1,2} };
    seq.command.timing='{ '{0,{}}, '{0,'{2}}, '{3,{}} };
    seq.start(agent.sequencer);
  endtask

~~~


Runtime qualification remains NOT_RUN.

## Success-dependent AXI operations

See [Skip AXI operations when required successful responses are missing](success_dependencies.md). Runtime qualification remains NOT_RUN.
