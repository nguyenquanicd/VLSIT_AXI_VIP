# Mixed sparse and external AXI regions

Enable sparse_mode before target starts. Use add_sparse_region for built-in byte storage and add_external_region for address windows handled by the existing external mailbox or typed target policy. The inclusive ranges must be disjoint. Every burst must fit completely inside one window, including its nominal masked write footprint. Each external window can independently allow reads and writes.

```systemverilog
axi_wide_if #(64,256,12,4,1,4,4,4) link(clk,rst_n);
initial begin
  link.sparse_mode=1;
  link.add_sparse_region(64'h1_0000_0000,64'h1_0000_ffff,1,1,2,1);
  link.add_external_region(64'h2_0000_0000,64'h2_0000_0fff,1,0);
  link.target();
end
```

Only permitted external requests publish a capture. External writes publish after the entire W burst has been assembled. Use the captured ticket in the reply and apply write_permitted before updating any external storage. The external policy controls its response data, code, delay, read gaps and USER fields. Sparse storage, default fill and sparse faults apply to local windows. A burst crossing a window returns DECERR. Malformed or forbidden requests return SLVERR without a policy ticket.

One target schedules B and R for both routes using ID ordering, QoS arbitration, interleave and backpressure. A blocked external response can hold up a later response with the same ID on that channel. Local replies never consume the external pending mailbox. External replies for local, stale or already answered tickets are discarded. Reset cancels outstanding transactions and reservations across both routes.

See [Arm AMBA AXI, address and response structure](https://documentation-service.arm.com/static/6425706579edab6d64fb6f54#page=46).

Runtime qualification remains NOT_RUN.
