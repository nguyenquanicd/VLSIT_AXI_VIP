# AXI4 · Concurrent wide reads and writes across IDs and burst types

## Usage

Build axi_wide_if.operation_t entries with write_en, address, id, kind (0 FIXED, 1 INCR, 2 WRAP), size as log2(bytes), beats and optional strobes. Pre-size reads. issue_window launches independent address, data and response workers. Transactions with repeated IDs complete in issue order per direction. Keep data in physical lanes even for unaligned and narrow beats. Reads fill beats. responses holds one B code or one R code per beat. Status 5 reports ID or RLAST errors. Call idle before use and reset the link following cancellation.

## Integration

AW 12–64, power-of-two DW 8–1024. Submit legal bursts per 4 KiB region. Set order_overlaps on axi_wide_if to serialize overlapping read/write and write/write bursts within a window.

Use sim/axi_vip.f from the VIP root with the UVM library available. Instantiate optional interfaces explicitly. Assign one owner per driven signal and provide reset and a testbench timeout.

## Implementation

- [hdl/axi_advanced.sv](../hdl/axi_advanced.sv)

See [advanced modes](modes.md), [profile API](profiles.md), [earlier extensions](extensions.md), [responder](responder.md) and [transfer tasks](block_api.md).

## Status

Design reference — Arm IHI 0022H, A3, A7 and ACE channels. Runtime qualification is NOT_RUN. Stimulus policies cannot serve as independent RTL DUTs.


## Queued wide AXI target with independent AW, W, AR, B and R channels

See the [peer and monitor API](peer_modes.md). Runtime qualification is deferred.

## Wide exclusive transfers

See [reservation tracking, masked updates and retry outcomes](exclusive.md).

## Optional wide AXI sidebands

See [USER channels](user_channels.md) for independent widths, beat queues, exclusive retries and passive stall observations.

## Wide response timing

See [response scheduling](response_timing.md) for optional QoS arbitration, per-beat read gaps and independent BREADY and RREADY patterns.

## Explicit byte bursts

See [Pack and unpack masked AXI byte payloads for explicit burst types](explicit_bursts.md). Runtime qualification remains NOT_RUN.

## Strided spans

See [Plan masked AXI rows across page boundaries with signed strides](strided_rows.md). Runtime qualification remains NOT_RUN.

## Sparse beat faults

See [Inject sparse AXI response errors by active byte and beat index](beat_faults.md). Runtime qualification remains NOT_RUN.

## Partial burst results

See [Extract partial AXI read results and reject responses before their prerequisites](partial_bursts.md). Runtime qualification remains NOT_RUN.

## Manager launch timing

See [Schedule AXI address launches and W beat gaps independently](launch_timing.md). Runtime qualification remains NOT_RUN.

## Explicit operation ordering

See [Order AXI wide operations by explicit response dependencies](explicit_dependencies.md). Runtime qualification remains NOT_RUN.

## Success-dependent AXI operations

See [Skip AXI operations when required successful responses are missing](success_dependencies.md). Runtime qualification remains NOT_RUN.

## Mixed sparse and external AXI regions

See [Mixed sparse and external AXI regions](mixed_regions.md). Runtime qualification remains NOT_RUN.
