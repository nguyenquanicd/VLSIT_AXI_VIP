# AXI4 · AXI burst reconstruction across five channels

## Usage

AW entries pair with W beats in acceptance order, even when W arrives early. Read and write completions use independent per-ID queues. words and strobes retain physical lanes. length is AxLEN. last and responses retain observed LAST flags and B or R responses.

Connect agent.monitor.transfers to a subscriber of axi_transfer. The existing samples port continues to publish axi_sample on the reference clock. Set cfg.en_monitor_ap to zero to suppress decoded publication. cfg.en_cov controls pin coverage construction and cfg.trace_en enables transaction logging.

The monitor holds an objection while a transfer is open. Its outstanding_ap publishes the current count, and in_reset records sampled reset state. cfg.drain_time_ns adds phase drain time. cfg.decode_limit defaults to 200000 sample clocks and zero disables expiration. Expiration flushes partial records with malformed set. Sampled reset publishes unfinished records with aborted_by_reset set before clearing the decoder.

For serial links choose a reference rate that resolves every protocol transition. Only the fields visible at sampled edges can be reconstructed.

The base driver calls item_done at completion, including cancellation. The completion enum distinguishes OK, ERROR, ABORTED_BY_RESET and TIMEOUT. The existing status is the BFM return code. Subclasses can override pre_drive, post_drive and post_observe. Payload comparison excludes timing, completion and diagnostic metadata. All scalar and queue payload fields retain physical positions. For a list of fields consult do_compare in the item and monitor sources.

Each published object is a new observation. Call clone() before retaining or modifying a received transaction.

## Integration

The standard interface decodes 32-bit data and four-bit IDs. Connect the wide target API separately for other widths.

Use sim/axi_vip.f from the VIP root with the UVM library available. Instantiate optional interfaces explicitly. Assign one owner per driven signal and provide reset and a testbench timeout.

## Implementation

- [uvm/axi_agent.svh](../uvm/axi_agent.svh)
- [uvm/axi_cfg.svh](../uvm/axi_cfg.svh)
- [uvm/axi_driver.svh](../uvm/axi_driver.svh)
- [uvm/axi_item.svh](../uvm/axi_item.svh)
- [uvm/axi_monitor.svh](../uvm/axi_monitor.svh)

See [target behavior](peer_modes.md), [combined transfers](combinations.md), [advanced modes](modes.md), [profile API](profiles.md), [earlier extensions](extensions.md), [responder](responder.md) and [transfer tasks](block_api.md).

## Status

Design reference — Arm IHI 0022H, A3, A7 and ACE channels. Runtime qualification is NOT_RUN. Stimulus policies cannot serve as independent RTL DUTs.


## ID-local response recovery

The monitor checks burst size, length, wrap alignment and increment boundaries for the 32-bit interface. Invalid headers, unmatched R/B handshakes, unknown response codes and last-beat errors surface as malformed records. The four additional stall assertions cover AW, AR, R and B. Expiration retires only affected transactions. The monitor reserves late R streams through RLAST, one B per write, and unmatched AW/W positions in channel order. If an expected handshake never arrives, reset before reusing the affected ID or write channel.

## Explicit prediction

See [passive register prediction](prediction.md) for wide monitor connections, byte handling and error filtering.
