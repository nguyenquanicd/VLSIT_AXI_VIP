# AXI4 · Unaligned byte windows and a stateful snoop responder

## Usage

Pre-size bytes for reads and call byte_window(wr,start_addr,bytes,codes). It uses masked edge writes and aligned bursts with up to 16 outstanding IDs per batch. Responses are transport codes. Seed whole snoop lines with fill and run snoop_policy beside the channel service as the sole consumer of requests.

## Integration

AW 12–64, power-of-two DW 8–1024. Submit legal bursts per 4 KiB region. Set order_overlaps on axi_wide_if to serialize overlapping read/write and write/write bursts within a window.

Use sim/axi_vip.f from the VIP root with the UVM library available. Instantiate optional interfaces explicitly. Assign one owner per driven signal and provide reset and a testbench timeout.

## Implementation

- [hdl/axi_advanced.sv](../hdl/axi_advanced.sv)
- [hdl/axi_block.svh](../hdl/axi_block.svh)

See [earlier extensions](extensions.md), [responder](responder.md) and [transfer tasks](block_api.md).

## Status

Design reference — Arm IHI 0022H, A3, A7 and ACE channels. Runtime qualification is NOT_RUN. Stimulus policies cannot serve as independent RTL DUTs.


## Wide AXI INCR, exact byte access and shared snoop directory

See the [advanced mode API and configuration](modes.md). Runtime qualification is deferred.


## Concurrent wide reads and writes across IDs and burst types

See the [combined mode API](combinations.md). Runtime qualification is deferred.


## Queued wide AXI target with independent AW, W, AR, B and R channels

See the [peer and monitor API](peer_modes.md). Runtime qualification is deferred.
