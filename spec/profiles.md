# AXI4 · Unaligned byte windows and a stateful snoop responder

## Usage

Pre-size bytes for reads and call byte_window(wr,start_addr,bytes,codes). It uses masked edge writes and aligned bursts with up to 16 outstanding IDs per batch. Responses are transport codes. Seed whole snoop lines with fill and run snoop_policy beside the channel service as the sole consumer of requests.

## Integration

32-bit address/data bus. Partial reads can touch adjacent bytes. Reserve windows for normal memory. The local line policy does not coordinate other caches.

Use sim/axi_vip.f from the VIP root with the UVM library available. Instantiate optional interfaces explicitly. Assign one owner per driven signal and provide reset and a testbench timeout.

## Implementation

- [hdl/axi_advanced.sv](../hdl/axi_advanced.sv)
- [hdl/axi_block.svh](../hdl/axi_block.svh)

See [earlier extensions](extensions.md), [responder](responder.md) and [transfer tasks](block_api.md).

## Status

Design reference — Arm IHI 0022H, A3, A7 and ACE channels. Runtime qualification is NOT_RUN. Stimulus policies cannot serve as independent RTL DUTs.
