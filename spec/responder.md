# AXI4 responder

Queued AXI4 target with concurrent read/write, per-ID response routing, narrow and unaligned lane support, lock metadata and exclusive response injection.

## Connection

Compile sim/axi_vip.f with UVM. Use axi_responder_if on the peer side and connect external pins by name. clk is the reference clock and rst_n is asynchronous active low. The axi_responder component in axi_vip_pkg is a separate active component. Do not attach another active driver to its outputs. For non-default widths see the parameterized UVM integration guide.

~~~systemverilog
// In the build phase of an environment that owns a virtual interface named bus
uvm_config_db #(virtual axi_responder_if)::set(this,"peer","vif",bus);
peer = axi_vip_pkg::axi_responder::type_id::create("peer",this);
~~~

Declare peer as axi_vip_pkg::axi_responder. The enclosing test owns phase objections. In UVM, subscribe to peer.observed. In direct mode, fork bus.serve() once and consume bus.requests directly. Do not use both consumers concurrently.

## Response policy

Use axi_responder_pkg::packet for exchanges. The fields data, mask and side are 32-bit queues. Transfer ownership after posting. The default next_reply policy consumes a preloaded bus.replies entry or returns an empty zero-delay packet. Set blocking_reply only when a policy is ready to supply packets before their deadline. Missing data reads as zero. A reset cancels the in-flight task. Legacy queue contents persist by default. Set flush_on_reset to discard stale policy entries.

Use read_replies for AR, replies for B. In FIFO mode responses follow acceptance order within each direction. Request meta packs LOCK, BURST, SIZE. Code 1 is EXOKAY. Disable automatic_exclusive for external reservation policy. Queue depth defaults to 16 per address channel.

## Limits

AW 12–64, power-of-two DW 8–1024. Submit legal bursts per 4 KiB region. Set order_overlaps on axi_wide_if to serialize overlapping read/write and write/write bursts within a window. See [extension API](extensions.md) for details. No qualification results.

## Companion API

Set exclusive on the sequence item for a naturally aligned exclusive request. Inspect the actual response code for EXOKAY. The issue_window task accepts up to sixteen aligned single-beat requests with distinct IDs and reorders replies into input order.

Use standalone interface tasks only with the corresponding driver quiescent, reset released and an external timeout. Do not run a second service loop on the same pins.


## Extended profile

[Outstanding multi-beat INCR, reservation tracking and separate snoop service](extensions.md). The extended profile documents optional modes beyond the baseline above. Verification is deferred.


## Unaligned byte windows and a stateful snoop responder

See the [profile API and configuration](profiles.md). Runtime qualification is deferred.


## Wide AXI INCR, exact byte access and shared snoop directory

See the [advanced mode API and configuration](modes.md). Runtime qualification is deferred.


## Concurrent wide reads and writes across IDs and burst types

See the [combined mode API](combinations.md). Runtime qualification is deferred.


## Queued wide AXI target with independent AW, W, AR, B and R channels

See the [peer and monitor API](peer_modes.md). Runtime qualification is deferred.


## Ticketed AXI responses

In FIFO mode use peer.post_read for R and peer.post for B. Ticket mode accepts responses in arbitrary order. Separate cyclic arbiters select the oldest eligible burst per ID for each direction. Read bursts may interleave at beat boundaries. A stalled beat retains its payload. A delayed response holds up later requests of the same ID and direction. Delay counts reference cycles after posting. Set depth high enough to hold all dependent requests.

Set bus.ticket_mode before starting serve. The default is FIFO. When ticket mode is enabled, respond once to each published packet whose needs_reply flag is set. Use the original handle delivered through peer.observed or bus.requests. Keep all published packets read-only. A missing reply waits until reset. A response submitted with post cannot resolve a ticket.

~~~systemverilog
// In a subscriber with access to peer and the observed request q
axi_responder_pkg::packet r = new();
r.data.push_back(32'h12);
if (q.needs_reply && !peer.reply_to(q,r))
  $warning("Stale or duplicate request");
~~~

reply_to returns zero for a foreign, duplicate, stale or unissued handle. It copies an accepted response before returning. Reset revokes outstanding tickets and their answers even when legacy queues persist. Direct interfaces provide the same reply_to function.

### Reset and ownership

Each observation is a packet snapshot with a monotonically increasing ticket and the current reset epoch. The UVM post method copies its argument. Configure flush_on_reset before service to discard pending requests and queued responses at an asserted reset during service. This includes any keyed policies, AXI read replies, UART mirror or USB endpoint queues present in this interface. Configuration tables and mapped storage remain separate. The default retains queued traffic. Direct users can call discard_queued while service is quiescent. Runtime qualification remains deferred.


## Parameterized UVM integration

AW, DW and IW select address, data and ID widths. Pre-size read beats. Optional attributes has one entry per operation and packs PROT, CACHE, QOS, REGION and exclusive. Empty attributes select zero sidebands. The direct task is issue_window_with_attributes. Inspect individual response codes for exclusive success. EXOKAY and OKAY both complete an exclusive request without a transport error. The default target policy delegates reservations and side effects to the application. Enable automatic_exclusive for per-ID reservation tracking and gate application writes with write_permitted.

See [interface types and example](typed_uvm.md).

## Wide exclusive transfers

See [reservation tracking, masked updates and retry outcomes](exclusive.md).

## Wide response timing

See [response scheduling](response_timing.md) for optional QoS arbitration, per-beat read gaps and independent BREADY and RREADY patterns.

## Optional wide storage policy

The [sparse AXI responder](sparse_target.md) supplies replies, enforces region permissions and manages exclusive writes when sparse_mode is enabled. External reply handling remains the default.

## Mixed sparse and external AXI regions

See [Mixed sparse and external AXI regions](mixed_regions.md). Runtime qualification remains NOT_RUN.
