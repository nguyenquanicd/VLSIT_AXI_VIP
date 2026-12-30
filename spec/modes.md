# AXI4 · Wide AXI INCR, exact byte access and shared snoop directory

## Usage

Call exact_bytes on the 32-bit interface for separate byte transactions without neighboring reads. Instantiate axi_wide_if #(AW,DW,IW) for full-width aligned bursts. Call idle before burst and pre-size read words. Status 1 indicates bad arguments, 2 a response error, 3 timeout and 4 reset. Reset both ends after timeout. Attach axi_snoop_if instances to axi_directory_pkg::directory. Call acquire with node index, address, exclusive flag, dirty flag and fallback line at serialized fill boundaries. State literals are in axi_line_pkg.

## Integration

AW 12–64, power-of-two DW 8–1024. Submit legal bursts per 4 KiB region. Set order_overlaps on axi_wide_if to serialize overlapping read/write and write/write bursts within a window.

Use sim/axi_vip.f from the VIP root with the UVM library available. Instantiate optional interfaces explicitly. Assign one owner per driven signal and provide reset and a testbench timeout.

## Implementation

- [hdl/axi_advanced.sv](../hdl/axi_advanced.sv)
- [hdl/axi_block.svh](../hdl/axi_block.svh)

See [profile API](profiles.md), [earlier extensions](extensions.md), [responder](responder.md) and [transfer tasks](block_api.md).

## Status

Design reference — Arm IHI 0022H, A3, A7 and ACE channels. Runtime qualification is NOT_RUN. Stimulus policies cannot serve as independent RTL DUTs.


## Concurrent wide reads and writes across IDs and burst types

See the [combined mode API](combinations.md). Runtime qualification is deferred.


## Queued wide AXI target with independent AW, W, AR, B and R channels

See the [peer and monitor API](peer_modes.md). Runtime qualification is deferred.
