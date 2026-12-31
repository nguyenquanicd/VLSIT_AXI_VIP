# Address and beat dependent AXI errors

Register rules on axi_wide_if before starting the [sparse target](sparse_target.md). Use add_sparse_fault(low,high,wr,code,beat,skip,limit). The byte range is inclusive. Set wr for writes. Code is SLVERR (2) or DECERR (3). Beat is zero-based within a burst and defaults to -1 for any beat. Skip initially ignores that many matching beats and limit caps injections. Both default to zero for immediate, unlimited injection.

The first eligible rule wins in insertion order. A skipped match can fall through to later rules. A beat matches at most once per rule regardless of how many lanes overlap. Check sparse_faults[i].hits for actual injections. The remaining skip counts and hits persist across reset. Normal decode and permission errors bypass rule processing.

Reads use the actual lanes of each FIXED, INCR or WRAP beat. A fault replaces that beat with zero data and the selected RRESP. Other beats retain their data and original timing. All beats including RLAST remain scheduled. A failed read response disarms its matching exclusive reservation.

Writes use asserted strobes only. The first failing beat determines the single BRESP. Scanning stops there and the entire write is suppressed before updating storage or invalidating other reservations. A failed exclusive comparison consumes no fault rule. Selection happens at AR acceptance or write assembly, so stalls and interleaving cannot consume additional hits.

sparse_errors counts tickets with one or more errors. sparse_bad_read_beats counts individual error beats, including decode errors. In the example the first rule injects once on the second read beat. The write rule skips one eligible beat and injects twice.

~~~systemverilog
  task automatic configure(virtual axi_wide_if #(40,128,8,4,8,4,4,8) link);
    link.sparse_mode=1;
    link.add_sparse_fault(40'h100,40'h13f,0,2'b10,1,0,1);
    link.add_sparse_fault(40'h130,40'h137,1,2'b11,-1,1,2);
  endtask
~~~


Runtime qualification remains NOT_RUN.

## Partial burst results

See [Extract partial AXI read results and reject responses before their prerequisites](partial_bursts.md). Runtime qualification remains NOT_RUN.
