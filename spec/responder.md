# AXI4 responder

Queued AXI4 target with concurrent read/write, per-ID response routing, narrow and unaligned lane support, lock metadata and exclusive response injection.

## Connection

Compile sim/axi_vip.f with UVM. Use axi_responder_if on the peer side and connect external pins by name. clk is the reference clock and rst_n is asynchronous active low. The axi_responder component in axi_vip_pkg is a separate active component. Do not attach another active driver to its outputs. For non-default interface parameters, call serve directly from the testbench instead of using the default-width component.

~~~systemverilog
// In the build phase of an environment that owns a virtual interface named bus
uvm_config_db #(virtual axi_responder_if)::set(this,"peer","vif",bus);
peer = axi_vip_pkg::axi_responder::type_id::create("peer",this);
~~~

Declare peer as axi_vip_pkg::axi_responder. The enclosing test owns phase objections. In UVM, subscribe to peer.observed. In direct mode, fork bus.serve() once and consume bus.requests directly. Do not use both consumers concurrently.

## Response policy

Use axi_responder_pkg::packet for exchanges. The fields data, mask and side are 32-bit queues. Transfer ownership after posting. The default next_reply policy consumes a preloaded bus.replies entry or returns an empty zero-delay packet. Set blocking_reply only when a policy is ready to supply packets before their deadline. Missing data reads as zero. A reset cancels the in-flight task. Queue contents persist across reset so the testbench must remove stale policy entries before deassertion.

Use read_replies for AR, replies for B. Within each direction responses follow acceptance order. Request meta packs LOCK, BURST, SIZE. Code 1 is EXOKAY. Disable automatic_exclusive for external reservation policy. Queue depth defaults to 16 per address channel.

## Limits

AW 12–64, power-of-two DW 8–1024. Submit legal bursts per 4 KiB region. For same-address dependencies, complete the first window before issuing the dependent one. See [extension API](extensions.md) for details. No qualification results.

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
