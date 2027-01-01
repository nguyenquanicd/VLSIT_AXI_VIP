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

**Current limits** — AW 12–64, power-of-two DW 8–1024. Submit legal bursts per 4 KiB region. Set order_overlaps on axi_wide_if to serialize overlapping read/write and write/write bursts within a window.


## Extended profile

[Outstanding multi-beat INCR, reservation tracking and separate snoop service](spec/extensions.md). The extended profile documents optional modes beyond the baseline above. Verification is deferred.


## Unaligned byte windows and a stateful snoop responder

See the [profile API and configuration](spec/profiles.md). Runtime qualification is deferred.


## Wide AXI INCR, exact byte access and shared snoop directory

See the [advanced mode API and configuration](spec/modes.md). Runtime qualification is deferred.


## Concurrent wide reads and writes across IDs and burst types

See the [combined mode API](spec/combinations.md). Runtime qualification is deferred.


## Queued wide AXI target with independent AW, W, AR, B and R channels

See the [peer and monitor API](spec/peer_modes.md). Runtime qualification is deferred.


## AXI burst reconstruction across five channels

See the [decoded transfer API](spec/monitor.md). Clone any published transaction before retaining or modifying it. Runtime qualification is deferred.


## Constrained stimulus and functional coverage

See [sequence classes and monitor coverage](spec/stimulus.md). Runtime qualification remains deferred.


## Sequenced operations

See [multi-step UVM operations](spec/services.md) for command fields and an example.


## Parameterized UVM integration

AW, DW and IW select address, data and ID widths. Pre-size read beats. Optional attributes has one entry per operation and packs PROT, CACHE, QOS, REGION and exclusive. Empty attributes select zero sidebands. The direct task is issue_window_with_attributes. Inspect individual response codes for exclusive success. EXOKAY and OKAY both complete an exclusive request without a transport error. The default target policy delegates reservations and side effects to the application. Enable automatic_exclusive for per-ID reservation tracking and gate application writes with write_permitted.

See [interface types and example](spec/typed_uvm.md).


## Wide AXI dependency scheduling

See [ordered windows](spec/ordering.md) for overlapping accesses with different IDs.

## Wide exclusive transfers

See [reservation tracking, masked updates and retry outcomes](spec/exclusive.md).

## UVM register layer

See [wide register access](spec/registers.md) for map geometry, byte enables and error handling.

## Explicit prediction

See [passive register prediction](spec/prediction.md) for wide monitor connections, byte handling and error filtering.

## Optional wide AXI sidebands

See [USER channels](spec/user_channels.md) for independent widths, beat queues, exclusive retries and passive stall observations.

## Wide response timing

See [response scheduling](spec/response_timing.md) for optional QoS arbitration, per-beat read gaps and independent BREADY and RREADY patterns.

## Base pin checks

See the [property inventory](spec/pin_checks.md) for strict_pins configuration, signal assumptions and runtime status.

## Parameterized pin checks

Added 11 optional [pin assertions and trigger covers](spec/wide_checks.md) for axi_wide_if. Runtime verification is deferred.

## Optional wide storage policy

The [sparse AXI responder](spec/sparse_target.md) supplies replies, enforces region permissions and manages exclusive writes when sparse_mode is enabled. External reply handling remains the default.

## Explicit byte bursts

See [Pack and unpack masked AXI byte payloads for explicit burst types](spec/explicit_bursts.md). Runtime qualification remains NOT_RUN.

## Strided spans

See [Plan masked AXI rows across page boundaries with signed strides](spec/strided_rows.md). Runtime qualification remains NOT_RUN.

## Sparse beat faults

See [Inject sparse AXI response errors by active byte and beat index](spec/beat_faults.md). Runtime qualification remains NOT_RUN.

## Partial burst results

See [Extract partial AXI read results and reject responses before their prerequisites](spec/partial_bursts.md). Runtime qualification remains NOT_RUN.

## Manager launch timing

See [Schedule AXI address launches and W beat gaps independently](spec/launch_timing.md). Runtime qualification remains NOT_RUN.

## Explicit operation ordering

See [Order AXI wide operations by explicit response dependencies](spec/explicit_dependencies.md). Runtime qualification remains NOT_RUN.

## Success-dependent AXI operations

See [Skip AXI operations when required successful responses are missing](spec/success_dependencies.md). Runtime qualification remains NOT_RUN.

## Mixed sparse and external AXI regions

See [Mixed sparse and external AXI regions](spec/mixed_regions.md). Runtime qualification remains NOT_RUN.
