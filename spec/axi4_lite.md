# AXI4-Lite pin interface

`axi_lite_if #(AW,DW,IW)` provides the five AXI4-Lite channels, with independent AW and W handshakes. Select a 32- or 64-bit data bus and an address width from 1 to 64 bits. The default `IW=0` uses the implicit fixed ID. Set `IW>0` to model an interoperable subordinate that reflects AXI IDs. Leave the one-bit ID placeholders out of ordinary ID-less DUT wiring.

The link modules expose native Lite pins and reuse the AXI wide engine on the testbench side. The engine projects requests onto one full-width INCR beat with fixed nonexclusive and nonbufferable attributes. Use the same clock and reset for a physical interface and its engine.

| Testbench role | Link | Engine geometry |
| --- | --- | --- |
| Manager | `axi_lite_manager_link` | `max(AW,12), DW, max(IW,1)` |
| Subordinate | `axi_lite_target_link` | `max(AW,12), DW, 1` |
| Passive | `axi_lite_monitor_link` | `max(AW,12), DW, max(IW,1)` |

The manager link checks that wide operations meet the Lite subset before accepting traffic. It rejects bursts, non-full-width sizes, locks, and addresses that would lose high bits on the physical bus. Use `axi_lite_seq #(AW,DW,IW)` with the matching `axi_wide_source`. Its `append_access(write_en,address,data,strobes,prot,id)` helper builds an operation with one full-width beat. WSTRB controls which byte lanes are written, including the zero-strobe case. Existing wide launch timing fields can place W before AW, AW before W, or both on the same edge. The window's response and timeout fields are unchanged.

The subordinate link uses one internal ID to preserve response order within reads and within writes. With ID reflection, two independent tag FIFOs retain IDs from accepted AW and AR handshakes until B and R handshakes. Set `ID_DEPTH` to bound pending addresses; the link backpressures a full address queue. W may arrive before AW. The same sparse-memory, region and external-response policies used by the wide target are available. The link maps an engine EXOKAY to SLVERR on Lite pins. Reset clears pending tags.

The passive link projects sampled Lite pins into a dedicated wide monitor interface without driving the physical bus. Its optional checks report early B or R responses, reflected-ID mismatches or order violations, and illegal response codes. The existing wide passive monitor and register predictor can consume single-beat observations. To check payload stability on the projected pins, enable `strict_pins` on the passive wide interface.

## Example wiring

~~~systemverilog
axi_lite_if #(20,64,3) pins(clk,rst_n);
axi_wide_if #(20,64,3) source_bus(clk,rst_n);
axi_wide_if #(20,64,1) target_bus(clk,rst_n);
axi_wide_if #(20,64,3) monitor_bus(clk,rst_n);
axi_lite_manager_link #(20,64,3) source_link(pins,source_bus);
axi_lite_target_link #(20,64,3,8) target_link(pins,target_bus);
axi_lite_monitor_link #(20,64,3) observe_link(pins,monitor_bus);
~~~

For a DUT integration, connect only the testbench role and passive observer needed at that boundary. The links provide direct interoperability for single-beat accesses that already fit the AXI4-Lite subset. Use the [native Lite width adapter](axi_to_lite.md#native-axi4-lite-width-conversion) between 32-bit and 64-bit Lite pins. See [AXI4 burst conversion](axi_to_lite.md) for full AXI interoperability, or [asynchronous AXI links](async_link.md) for independent clocks. Runtime qualification is deferred.

[Arm IHI 0022H.c, AXI4-Lite definition and ID reflection](https://documentation-service.arm.com/static/602a9df190ee6824a1e02b98#page=120)
