# AXI sequenced operations

Use exact_bytes for byte-wide peripheral accesses. byte_window may read adjacent bytes around an unaligned range. Its aligned interior uses concurrent bursts. Both report response codes.

## Example inside a UVM task

```systemverilog
axi_exact_bytes_seq s = new();
s.command.p_wr=0;
s.command.p_address='h1003;
s.command.p_bytes='{0,0,0};
s.start(agent.sequencer);
```

[Service commands](../uvm/axi_services.svh)

| Sequence | Inputs | In/out | Outputs |
|---|---|---|---|
| axi_byte_window_seq | p_wr, p_start_addr | p_bytes | p_codes |
| axi_exact_bytes_seq | p_wr, p_address | p_bytes | p_codes |

## Dependent operations

Queue distinct axi_item instances or the corresponding command classes (replace the final _seq with _cmd) in axi_chain_seq.requests. The sequence locks the sequencer, clones each request and stores the completed copy in results. Override prepare_step to consume earlier results before sending the next request. first_error is zero based and defaults to −1. Set stop_on_error to zero to continue after a device error. Reset or watchdog abort always stops the chain.

Each service uses the existing active driver's hooks and watchdog. Configure all arguments explicitly. Use command.completion and command.status first. Output and in/out arguments may be stale after cancellation. Inspect protocol fields for device outcomes. Sequencer ownership does not imply a continuous chip select or a bus lock.


Runtime qualification remains deferred.


## Wide AXI dependency scheduling

See [ordered windows](ordering.md) for overlapping accesses with different IDs.

## UVM register layer

See [wide register access](registers.md) for map geometry, byte enables and error handling.

## Optional wide AXI sidebands

See [USER channels](user_channels.md) for independent widths, beat queues, exclusive retries and passive stall observations.

## Wide response timing

See [response scheduling](response_timing.md) for optional QoS arbitration, per-beat read gaps and independent BREADY and RREADY patterns.

## Parameterized pin checks

Added 11 optional [pin assertions and trigger covers](wide_checks.md) for axi_wide_if. Runtime verification is deferred.

## Optional wide storage policy

The [sparse AXI responder](sparse_target.md) supplies replies, enforces region permissions and manages exclusive writes when sparse_mode is enabled. External reply handling remains the default.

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
