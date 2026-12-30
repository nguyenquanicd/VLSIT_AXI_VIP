# AXI4 legacy single-request contract

AXI4 single beat, aligned 32-bit, ID 0, independent AW/W handshakes. Single-request API excludes Bursts, outstanding requests, exclusive accesses.

Drive pins (name and optional width) — awaddr:32 awvalid awlen:8 awsize:3 awburst:2 awid:4 wvalid wdata:32 wstrb:4 wlast bready arvalid araddr:32 arlen:8 arsize:3 arburst:2 arid:4 rready. Sense pins — awready wready bvalid bresp:2 bid:4 arready rvalid rdata:32 rresp:2 rlast rid:4.
Request fields — addr:32 data:32 write. Default example — `addr=0; data=1; write=1;`.

Supply clk and active-low rst_n. The active driver begins on falling edges. One tick is one clk period. Configure serial timing through clk and the fields above. Use one clock period per CAN or USB bit and two per SPI or I2S bit. Connect split output enables to external pad logic. A low-drive request on an open-drain bus pulls the line low, otherwise release it. Bind passive observations to the corresponding interface pins externally.

The sequence retains the request object. Inspect its aborted flag and 32-bit result after completion. The result holds read samples for implemented read paths. Unsupported responses are outside this draft. The monitor publishes one sample per rising edge outside reset. Coverage samples the low bit of awaddr and awready. The assertion in requirements.csv is a proposed check only.

No approved baseline. Specification intake, protocol and independent DUT research, trace planning, architecture review and qualification remain pending.

See [block transfers](block_api.md) for extended behavior.
