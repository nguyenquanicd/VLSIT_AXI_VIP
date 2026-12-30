# AXI4 block API

Aligned narrow and full-width FIXED, INCR and WRAP bursts with IDs, byte strobes, per-beat responses and independent write channels. Reference profile — Arm IHI 0022H, A3 and A4.

Create a axi_seq and assign transaction = axi_item::type_id::create("request") on that sequence. Set transaction.extended_mode to 1. Fill transaction.words and optional masks using push_back before starting on the active sequencer. Each entry is a 32-bit four-state value. Set the scalar options explicitly as needed. These options are independent of the original single-request fields.

One queue entry per beat, already positioned on bus lanes. Size is log2(bytes). Burst 0/1/2 selects FIXED/INCR/WRAP. Masks override WSTRB. One response for writes, one per read beat. Reads replace words. Use cache values legal for the address region.

| Transaction field | Initial value |
|---|---|
| opt_addr | 0 |
| opt_write | 0 |
| opt_id | 0 |
| opt_size | 2 |
| opt_burst | 1 |
| opt_prot | 0 |
| opt_cache | 0 |
| opt_qos | 0 |
| opt_region | 0 |

Status 0 indicates task completion, 1 rejects an invalid option or length, 2 reports a bus or frame error, 3 reports busy or arbitration loss, and 4 reports reset or watchdog expiry. Inspect responses and words after the sequence finishes. A partial result following reset is invalid. Increase cfg.max_cycles for long transfers.

The initial single-role scope is extended below. This is an unqualified source extension. Pin samples are available through monitor.samples. They do not constitute a protocol decoder or compliance evidence.


## Updated scope

AXI4 independent queues, unaligned INCR/FIXED, exclusive signaling and concurrent ID windows. Set exclusive on the sequence item for a naturally aligned exclusive request. Inspect the actual response code for EXOKAY. The issue_window task accepts up to sixteen aligned single-beat requests with distinct IDs and reorders replies into input order.

AW 12–64, power-of-two DW 8–1024. Submit legal bursts per 4 KiB region. Set order_overlaps on axi_wide_if to serialize overlapping read/write and write/write bursts within a window. See [responder usage](responder.md).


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

## UVM register layer

See [wide register access](registers.md) for map geometry, byte enables and error handling.
