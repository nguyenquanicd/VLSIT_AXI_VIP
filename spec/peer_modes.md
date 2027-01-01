# AXI4 · Queued wide AXI target with independent AW, W, AR, B and R channels

## Usage

Run axi_wide_if.target on a link driven by an external manager. Get request_t from captured, construct a fresh reply_t, copy ticket, populate data for reads and codes for either direction, set delay_cycles and put into pending. The target assembles W in AW order even if data arrives first. It orders responses per ID, allows cross-ID reordering and rotates read bursts after each beat when allow_interleave is set. Use stall_aw, stall_ar and stall_w to pause individual request channels. max_outstanding bounds each direction. max_buffered_w bounds the write queue.

## Integration

Every accepted request needs a reply. Missing read words and codes default to zero. Malformed requests return SLVERR. Reset cancels outstanding tickets.

Use sim/axi_vip.f from the VIP root with the UVM library available. Instantiate optional interfaces explicitly. Assign one owner per driven signal and provide reset and a testbench timeout.

## Implementation

- [hdl/axi_advanced.sv](../hdl/axi_advanced.sv)

See [combined transfers](combinations.md), [advanced modes](modes.md), [profile API](profiles.md), [earlier extensions](extensions.md), [responder](responder.md) and [transfer tasks](block_api.md).

## Status

Design reference — Arm IHI 0022H, A3, A7 and ACE channels. Runtime qualification is NOT_RUN. Stimulus policies cannot serve as independent RTL DUTs.

## Wide exclusive transfers

See [reservation tracking, masked updates and retry outcomes](exclusive.md).

## Optional wide AXI sidebands

See [USER channels](user_channels.md) for independent widths, beat queues, exclusive retries and passive stall observations.

## Mixed sparse and external AXI regions

See [Mixed sparse and external AXI regions](mixed_regions.md). Runtime qualification remains NOT_RUN.
