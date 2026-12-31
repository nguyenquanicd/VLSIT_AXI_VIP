# AXI wide window ordering

Set order_overlaps on axi_wide_if before issuing a window. The interface reads this setting once per window. Direct callers of issue_window and issue_window_with_attributes and the axi_wide_driver use the same scheduler. The default is zero to preserve independent address streams for concurrency stress.

~~~systemverilog
task automatic ordered_pair(virtual axi_wide_if #(40,128,8) bus);
  axi_bus_types_pkg::geometry #(40,128,8)::operation_t ops[$],op;
  int status;
  op.address=40'h1020; op.size=4; op.kind=1;
  op.write_en=1; op.id=3; op.beats.push_back(128'h1234);
  ops.push_back(op);
  op.write_en=0; op.id=7; op.beats[0]='x;
  ops.push_back(op);
  bus.order_overlaps=1;
  bus.issue_window(ops,1000,status);
  if(!status) $display("Read returned %h",ops[1].beats[0]);
endtask
~~~

For every pair in submission order, intersect their inclusive byte ranges. If either is a write and the ranges overlap, hold the later address and any associated write data until the earlier B or final R handshake. This includes different IDs, exclusive accesses and partial transfers. Reads can overlap other reads. FIXED covers a single transfer, INCR includes the unaligned first beat and WRAP covers the complete wrap region.

The scheduler conservatively includes masked lanes within the transfer and treats equal addresses in different regions as potential aliases. It preserves the original per-channel order, so a blocked head can delay disjoint operations behind it. Comparisons grow quadratically with window length. Split very large windows as needed.

A response error retires a dependency and sets status 2. Check individual response codes before consuming results. Split requests across windows for data-dependent decisions or to stop on the first failed response. Budget enough cycles for all dependencies. A reset, malformed response stream or timeout aborts the outstanding window. The responder must be able to complete earlier requests without waiting for dependent requests.

This is a source scheduling option. It does not provide memory barriers across managers or track aliases through remapping. Runtime qualification is pending.

## Wide exclusive transfers

See [reservation tracking, masked updates and retry outcomes](exclusive.md).

## Wide response timing

See [response scheduling](response_timing.md) for optional QoS arbitration, per-beat read gaps and independent BREADY and RREADY patterns.

## Strided spans

See [Plan masked AXI rows across page boundaries with signed strides](strided_rows.md). Runtime qualification remains NOT_RUN.

## Partial burst results

See [Extract partial AXI read results and reject responses before their prerequisites](partial_bursts.md). Runtime qualification remains NOT_RUN.

## Manager launch timing

See [Schedule AXI address launches and W beat gaps independently](launch_timing.md). Runtime qualification remains NOT_RUN.

## Explicit operation ordering

See [Order AXI wide operations by explicit response dependencies](explicit_dependencies.md). Runtime qualification remains NOT_RUN.

## Success-dependent AXI operations

See [Skip AXI operations when required successful responses are missing](success_dependencies.md). Runtime qualification remains NOT_RUN.
