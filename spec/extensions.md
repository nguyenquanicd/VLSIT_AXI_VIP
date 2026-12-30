# AXI4 · Outstanding multi-beat INCR, reservation tracking and separate snoop service

## API

Call burst_window(wr, addresses, lengths, payload, codes) on the host. Supply lengths in beats and concatenate data in request order. Response IDs reassemble reads. The responder tracks exclusive reads by ID, address, count, burst and size. A write invalidates overlapping reservations. The last write side entry indicates whether a policy should apply the write. Set automatic_exclusive=0 for user response control. For coherent simulations instantiate axi_snoop_if independently. Its serve task posts AC metadata and consumes queued CR flags and optional CD words.

## Integration limits

AW 12–64, power-of-two DW 8–1024. Submit legal bursts per 4 KiB region. Set order_overlaps on axi_wide_if to serialize overlapping read/write and write/write bursts within a window.

Use the updated sim/axi_vip.f from the repository root with UVM compiled first. Additional standalone interfaces and modules require explicit instantiation. The default UVM agent does not automatically enable them. Run standalone tasks only while their pins have no other active driver. Provide external reset and timeout handling.

## Source map

- [hdl/axi_advanced.sv](../hdl/axi_advanced.sv)
- [hdl/axi_responder_if.sv](../hdl/axi_responder_if.sv)
- [hdl/axi_if.sv](../hdl/axi_if.sv)
- [hdl/axi_block.svh](../hdl/axi_block.svh)

## Reference and evidence

Design reference — Arm IHI 0022H, A3, A7 and ACE channels. Development source only. Simulation, conformance, coverage, mutation and independent RTL qualification are NOT_RUN. Never substitute these stimulus utilities for a separately sourced RTL DUT.


## Unaligned byte windows and a stateful snoop responder

See the [profile API and configuration](profiles.md). Runtime qualification is deferred.


## Wide AXI INCR, exact byte access and shared snoop directory

See the [advanced mode API and configuration](modes.md). Runtime qualification is deferred.


## Concurrent wide reads and writes across IDs and burst types

See the [combined mode API](combinations.md). Runtime qualification is deferred.


## Queued wide AXI target with independent AW, W, AR, B and R channels

See the [peer and monitor API](peer_modes.md). Runtime qualification is deferred.
