# AXI wide sparse responder

Configure the interface before starting target(). Set sparse_mode for built-in storage. Use external regions to share the same target with a mailbox or UVM policy. Leave sparse_mode clear to send all requests to the external policy.

```systemverilog
  logic clk,rst_n;
  axi_wide_if #(64,256,12,4,1,4,4,4) link(clk,rst_n);
  initial begin
    link.sparse_mode=1;
    link.add_sparse_region(64'h1_0000_0000,64'h1_0000_ffff,1,1,2,1);
    link.add_sparse_region(64'h2_0000_0000,64'h2_0000_ffff,1,0,4,0);
    link.sparse_bytes[64'h2_0000_0000]=8'hac;
    link.sparse_buser=4'h1;
    link.sparse_ruser=4'h2;
    link.prioritize_qos=1;
    link.target();
  end
```

## Address and timing policy

Without regions the entire address space accepts reads and writes. add_sparse_region takes inclusive endpoints, read and write enables, initial delay and gap between read beats. Register disjoint regions before target startup. With regions enabled the whole burst footprint must fit one region, including masked bytes. An unmapped or crossing burst receives DECERR. Permission failures and malformed requests receive SLVERR. No partial writes survive rejection. A known AxLEN preserves the requested response length even when another address field is unknown.

Storage uses byte addresses at the full AW width. Preload sparse_bytes before traffic. Missing active bytes use sparse_fill, initially zero. Inactive read lanes return zero. FIXED, INCR and WRAP use the same word calculation as reservation invalidation. Later strobes win on repeated bytes. Unknown WLAST, WSTRB or selected data rejects the assembled write. Drive sparse_buser and sparse_ruser to set response metadata.

## Ordering and reset

A read snapshots bytes at AR acceptance. A write commits when its address and data are assembled. Reads precede writes assembled on the same edge. Latency, QoS, interleave and stalls affect reply delivery only. Sparse mode enables the existing [exclusive monitor](exclusive.md). A failed reservation returns OKAY without mutation. A successful exclusive write returns EXOKAY. Errors suppress storage updates and invalidation of other IDs.

sparse_committed counts permitted write transactions including zero strobes. sparse_failed_exclusive counts OKAY exclusive failures. sparse_errors counts rejected requests once per ticket. Counters persist through reset. Reset discards outstanding work and reservations. Bytes persist unless sparse_clear_on_reset is set, which also clears preloads when starting under reset.

This responder provides stimulus only. Independent RTL qualification is still required. Runtime status is NOT_RUN.

## Sparse beat faults

See [Inject sparse AXI response errors by active byte and beat index](beat_faults.md). Runtime qualification remains NOT_RUN.

## Mixed sparse and external AXI regions

See [Mixed sparse and external AXI regions](mixed_regions.md). Runtime qualification remains NOT_RUN.
