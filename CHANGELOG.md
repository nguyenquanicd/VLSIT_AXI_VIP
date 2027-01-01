# Unreleased

Initial unverified initiator and pin monitor preview.

Managed wide and compact responders can monitor configurable aligned exclusive reservation granules, with byte-strobe invalidation for the configured block.

The wide responder can disable exclusive monitoring separately for built-in and externally serviced sparse windows. Successful accesses in those windows return OKAY.

## Unreleased block API

Aligned narrow and full-width FIXED, INCR and WRAP bursts with IDs, byte strobes, per-beat responses and independent write channels. Verification deferred.


## Responder extension

Queued AXI4 target with concurrent read/write, per-ID response routing, narrow and unaligned lane support, lock metadata and exclusive response injection. [Integration and limitations](spec/responder.md). Verification deferred.


## Unreleased extended profile

Outstanding multi-beat INCR, reservation tracking and separate snoop service. See [integration notes](spec/extensions.md).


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


## ID-local response recovery

The monitor checks burst size, length, wrap alignment and increment boundaries for the 32-bit interface. Invalid headers, unmatched R/B handshakes, unknown response codes and last-beat errors surface as malformed records. The four additional stall assertions cover AW, AR, R and B. Expiration retires only affected transactions. The monitor reserves late R streams through RLAST, one B per write, and unmatched AW/W positions in channel order. If an expected handshake never arrives, reset before reusing the affected ID or write channel.

Runtime qualification remains deferred.


## Ticketed AXI responses

In FIFO mode use peer.post_read for R and peer.post for B. Ticket mode accepts responses in arbitrary order. Separate cyclic arbiters select the oldest eligible burst per ID for each direction. Read bursts may interleave at beat boundaries. A stalled beat retains its payload. A delayed response holds up later requests of the same ID and direction. Delay counts reference cycles after posting. Set depth high enough to hold all dependent requests.

See [response policy and reset behavior](spec/responder.md).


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

## AXI4-Lite pin profile

Added 32/64-bit Lite pins, manager and subordinate links, ordered ID reflection, passive checks, and a UVM single-beat sequence. [Integration](spec/axi4_lite.md). Runtime qualification deferred.

## AXI4 burst conversion to AXI4-Lite

Added independent read/write conversion, FIXED/INCR/WRAP address progression, width and byte-lane mapping, response aggregation, and exclusive-write failure semantics. [Integration](spec/axi_to_lite.md). Runtime qualification deferred.
