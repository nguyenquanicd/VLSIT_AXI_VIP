# AXI4 · axi_vip

**Development preview · NOT_RUN · no approved gates**

Aligned narrow and full-width FIXED, INCR and WRAP bursts with IDs, byte strobes, per-beat responses and independent write channels. See [current limits](spec/responder.md).

[Draft contract](spec/axi_vip_spec.md) · [Interface and transfer task](hdl/axi_if.sv) · [Active example](examples/quickstart/axi_quickstart.sv) · [Passive example](examples/passive/axi_passive.sv)

Compile UVM first and expose its macro headers. From this root use sim/quickstart.f or sim/passive.f. From an external directory use `python /path/to/sim/run.py quickstart vlog -sv +incdir+/path/to/uvm/src` with UVM mapped. Instantiate axi_if(clk,rst_n) in your top, connect the peer pins, create the example environment in your test and set its virtual interface using the vif key. The active example issues one default request. The passive environment relies on the enclosing test for phase duration.

The sample stream is agent.monitor.samples. The item test checks constructor defaults only. No simulation, interoperability, coverage closure or release claim.

[Checker](hdl/axi_checker.sv) · [Preview configuration](spec/vip_config.json) · [Parent catalog](https://github.com/nguyenquanicd/VLSIT_OPEN_VIP_CORE)

The preview configuration documents the source interface. It has not been approved as a flow input. The self-test covers item construction only. The shared base snapshot comes from VLSIT_ASIC_VIP_DESIGN_AI_FLOW d27f1da35e6d.

## Extended transfers

[Block API, protocol options and limitations](spec/block_api.md) · Development source, verification deferred.


## Responder extension

Queued AXI4 target with concurrent read/write, per-ID response routing, narrow and unaligned lane support, lock metadata and exclusive response injection. [Integration and limitations](spec/responder.md). Verification deferred.


Set exclusive on the sequence item for a naturally aligned exclusive request. Inspect the actual response code for EXOKAY. The issue_window task accepts up to sixteen aligned single-beat requests with distinct IDs and reorders replies into input order.

**Current limits** — Wide bursts use power-of-two DW 8–1024, AW 12–64, one outstanding burst, aligned within one 4 KiB page. Concurrent ID windows use the 32-bit API. The interconnect routes snoops and orders fills.


## Extended profile

[Outstanding multi-beat INCR, reservation tracking and separate snoop service](spec/extensions.md). The extended profile documents optional modes beyond the baseline above. Verification is deferred.


## Unaligned byte windows and a stateful snoop responder

See the [profile API and configuration](spec/profiles.md). Runtime qualification is deferred.


## Wide AXI INCR, exact byte access and shared snoop directory

See the [advanced mode API and configuration](spec/modes.md). Runtime qualification is deferred.
