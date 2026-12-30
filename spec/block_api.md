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

Deferred scope — One burst in flight, no exclusive or unaligned transactions, no coherency extensions. This is an unqualified source extension. Pin samples are available through monitor.samples. They do not constitute a protocol decoder or compliance evidence.
