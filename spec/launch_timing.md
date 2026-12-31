# AXI wide manager launch timing

Pass a timing queue after status in issue_window_with_attributes or populate timing on the wide UVM item. Entries follow the original operations array. A missing trailing entry uses zero gaps. Each entry contains address_gap and a w_gaps queue. An empty or omitted timing queue uses the existing launch cadence.

Address gaps delay AW for writes and AR for reads after ordered predecessors retire and the corresponding address channel reaches that operation. Each write gap delays its W beat after the preceding beat handshakes, or after the W channel reaches the operation for the initial beat. A nonempty W gap queue must have one entry per beat and belongs only to a write operation. The W channel preserves write order while running independently of the AW schedule.

Gaps count extra cycles with VALID low. Once VALID is asserted, the offer stays stable until READY. Dependency rules and the shared window deadline still apply. These settings can be combined with independent BREADY and RREADY patterns and target-side response delays.

The example gives the first write data beat an opportunity to precede its address, inserts two cycles before the second W beat and delays an unrelated read address by three cycles. Actual handshake order depends on the target.

~~~systemverilog
  import axi_vip_pkg::*;
  task automatic example(axi_wide_source #(40,128,8) agent);
    axi_wide_seq #(40,128,8) seq=new();
    logic [7:0] payload[$];
    repeat(32) payload.push_back(8'h7c);
    if(!seq.command.append_burst(1,40'h100,3,1,4,2,payload,{})) return;
    if(!seq.command.append_burst(0,40'h200,4,1,4,2,{},{})) return;
    seq.command.timing='{ '{5,'{0,2}}, '{3,{}} };
    seq.start(agent.sequencer);
  endtask
~~~


Runtime qualification remains NOT_RUN.

## Explicit operation ordering

See [Order AXI wide operations by explicit response dependencies](explicit_dependencies.md). Runtime qualification remains NOT_RUN.

## Success-dependent AXI operations

See [Skip AXI operations when required successful responses are missing](success_dependencies.md). Runtime qualification remains NOT_RUN.
