# AXI stimulus and coverage

For a full-width INCR window use axi_window_seq with reads and writes independently set to 0–16, at least one nonzero. Arrays ra and wa contain aligned addresses. rl and wl count 1–256 beats within a 4 KiB page. Override flattened data after randomization. The window may issue both directions at once. Each direction uses slot indices as IDs. Inspect read_data in request order and read_codes/write_codes per ID, with the last nonzero read response retained. Serialize overlapping dependent accesses explicitly.

The active agent supplies cfg to its sequencer. Use the block sequence for combinations or a named variant for a fixed constraint. The sequence randomizes at start if the caller has not randomized it. Each start consumes one configuration. Read last_item after completion. A window holds the sequencer until all slots complete or the watchdog aborts it. Set max_cycles for the entire request. Span counts decoded words.

The opt-in axi_error_seq drives RESERVED_BURST for one sample and restores idle. Its exp_chk_id names axi_chk_pkg::FAULT_ID. Use a four-state simulator for X injection. A peer can accept an invalid transfer or remain stalled. Isolate negative traffic and reset the peer before resuming normal operation. An expected ID does not suppress or confirm the assertion.

## Sequence classes

- axi_block_seq
- axi_read_seq
- axi_write_seq
- axi_fixed_seq
- axi_increment_seq
- axi_wrap_seq
- axi_exclusive_seq
- axi_page_end_seq
- axi_window_seq
- axi_error_seq

## Example inside a UVM task

```systemverilog
axi_block_seq s = new();
if (!s.randomize() with { count == 1; }) $fatal;
s.start(agent.sequencer);
```

## Coverage

With en_cov enabled the monitor supplies the subscriber independently of external listeners. COV-AXI-OUTCOME samples malformed and reset-aborted records. COV-AXI-MODES excludes those records and crosses write_en with span and each remaining field individually.

Observed fields include write_en, burst, size, exclusive, id. These are coverage definitions. No coverage percentage or compliance result is available.

## Source files

- [hdl/axi_block.svh](../hdl/axi_block.svh)
- [hdl/axi_checker.sv](../hdl/axi_checker.sv)
- [hdl/axi_chk_pkg.sv](../hdl/axi_chk_pkg.sv)
- [uvm/axi_agent.svh](../uvm/axi_agent.svh)
- [uvm/axi_coverage.svh](../uvm/axi_coverage.svh)
- [uvm/axi_driver.svh](../uvm/axi_driver.svh)
- [uvm/axi_item.svh](../uvm/axi_item.svh)
- [uvm/axi_monitor.svh](../uvm/axi_monitor.svh)
- [uvm/axi_vip_pkg.sv](../uvm/axi_vip_pkg.sv)
- [uvm/seq/axi_library.svh](../uvm/seq/axi_library.svh)


## Sequenced operations

See [multi-step UVM operations](services.md) for command fields and an example.


## Wide AXI dependency scheduling

See [ordered windows](ordering.md) for overlapping accesses with different IDs.
