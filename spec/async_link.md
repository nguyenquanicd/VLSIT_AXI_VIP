# Asynchronous AXI links

Use `axi_async_link` between two `axi_wide_if` interfaces or `axi_lite_async_link` between two `axi_lite_if` interfaces. Each interface has its own clock and reset. Match the two interface geometries and the link parameters. Set `AW_DEPTH`, `W_DEPTH`, `B_DEPTH`, `AR_DEPTH` and `R_DEPTH` independently to powers of two of at least two. `SYNC_STAGES` defaults to two.

Each channel crosses through its own FIFO. AW, W and AR move toward the subordinate. B and R move toward the manager. All five channels retain their order and apply backpressure independently. W can arrive before AW. A full write-response queue does not block read responses. On AXI4 the bridge carries burst fields, IDs, locks, protection, cache, QoS, region, LAST and the independently sized USER pins. AXI4-Lite carries its physical channel fields and any configured reflected IDs. Optional placeholder pins are driven zero when their width parameter is zero. The links preserve endpoint ordering and response semantics across the crossing.

Either reset assertion flushes the crossing in both directions. The link reset outputs deassert in their respective clock domains after synchronization. Keep both reference clocks running for release. Use these outputs to coordinate reset of the attached endpoints or abort their outstanding requests together. Requests that reached a subordinate before reset may already have taken effect. Recovery starts with empty channel queues.

~~~systemverilog
axi_wide_if #(32,128,4,7,12,1,3,8) upstream(src_clk,src_rst_n);
axi_wide_if #(32,128,4,7,12,1,3,8) downstream(dst_clk,dst_rst_n);
wire src_link_rst_n,dst_link_rst_n;

axi_async_link #(
  .AW(32),.DW(128),.IW(4),.AWUW(7),.WUW(12),.BUW(1),.ARUW(3),.RUW(8),
  .W_DEPTH(8),.R_DEPTH(8)
) bridge(upstream,downstream,src_link_rst_n,dst_link_rst_n);
~~~

## Asynchronous AXI4 to AXI4-Lite conversion

Use `axi_to_lite_async` when the manager drives full AXI4 and the subordinate exposes AXI4-Lite on another clock. The wrapper runs the existing [burst converter](axi_to_lite.md) on the full-side clock and crosses its single-beat Lite channels. It preserves the converter's address progression, byte-lane mapping, error aggregation and exclusive-access policy. Either endpoint reset clears both the converter and the crossing. Connect the exposed reset outputs to the corresponding traffic owners. The crossing may need additional synchronization cycles after the converter leaves reset.

~~~systemverilog
axi_wide_if #(32,128,4) manager_bus(src_clk,src_rst_n);
axi_lite_if #(32,32) target_pins(dst_clk,dst_rst_n);
wire manager_link_rst_n,target_link_rst_n;

axi_to_lite_async #(.AW(32),.DW(128),.IW(4),.LAW(32),.LDW(32))
  bridge(manager_bus,target_pins,manager_link_rst_n,target_link_rst_n);
~~~

For native AXI4-Lite pins with different data widths, use [axi_lite_width_adapter](axi_to_lite.md#native-axi4-lite-width-conversion) with `ASYNC=1`.

Both asynchronous converters support [peripheral address windows](axi_to_lite.md#peripheral-address-windows). Address admission runs on the source clock before translated Lite transactions enter the crossing.

The FIFO uses Gray-coded pointers with synchronizer registers. The integration is responsible for CDC constraints, including timing and skew constraints on Gray-pointer crossings and the bundled memory data path. Runtime qualification remains NOT_RUN.

[Arm AMBA AXI specification, independent channels and VALID/READY handshake](https://documentation-service.arm.com/static/6425706579edab6d64fb6f54#page=25)
