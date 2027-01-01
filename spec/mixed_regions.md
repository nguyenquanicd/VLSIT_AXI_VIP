# Mixed sparse and external AXI regions

Enable sparse_mode before target starts. Use add_sparse_region for built-in byte storage and add_external_region for address windows handled by the existing external mailbox or typed target policy. The inclusive ranges must be disjoint. Every burst must fit completely inside one window, including its nominal masked write footprint. Each external window can independently allow reads and writes. Both region APIs also accept a trailing `supports_exclusive` setting, which defaults to enabled.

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

## Exclusive monitor support

Disable monitoring for a window by passing zero as the last argument. The setting describes the behavior of the addressed subordinate and is independent of the region's storage policy.

~~~systemverilog
link.add_sparse_region(64'h3000, 64'h3fff, 1, 1, 0, 0, 0, 0);
link.add_external_region(64'h4000, 64'h4fff, 1, 1, 0);
~~~

A legal exclusive read in either of these windows returns ordinary read data and `OKAY` on success and creates no reservation. A legal exclusive write in either window updates permitted byte lanes as an ordinary write and returns `OKAY` on success. Decode, permission and policy errors still apply. A permitted write can invalidate another reservation if its strobes touch the monitored range.

For external windows, the captured request keeps its `exclusive` flag and sets `exclusive_unsupported`. Apply `write_permitted` and application error policy before updating external storage. The target maps successful external replies for such exclusive accesses to `OKAY`. A manager should stop the exclusive sequence when its read returns `OKAY`.

See [Arm AMBA AXI, exclusive access and subordinate support](https://community.arm.com/cfs-file/__key/communityserver-discussions-files/476/IHI0022H_5F00_amba_5F00_axi_5F00_protocol_5F00_spec.pdf#page=97).

See [Arm AMBA AXI, address and response structure](https://documentation-service.arm.com/static/6425706579edab6d64fb6f54#page=46).

Runtime qualification remains NOT_RUN.
