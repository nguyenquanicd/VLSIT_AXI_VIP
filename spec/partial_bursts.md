# Partial AXI burst results

After the wide source command returns, call read_results(index,bytes,codes,flags) for an original read operation. Output positions follow FIXED, INCR or WRAP beat order and ascending active byte lane within each beat. Offsets remain consistent for unaligned and narrow transfers.

The method returns true when it can decode the result shape. Use only bytes with flag zero. Other positions contain X. codes retains observed RRESP for each received beat, repeated per active lane, and contains X for missing beats. Request validity and the window outcome remain in command status.

| Flag | Meaning |
|---|---|
| 0 | Usable byte |
| 1 | No stored response beat at this position |
| 2 | SLVERR |
| 4 | DECERR |
| 8 | Unknown RRESP or EXOKAY on an ordinary read |
| 16 | Unknown data on an otherwise successful lane |

A beat with bad RLAST is excluded before its response or data is stored. Previously captured beats remain available after reset, timeout, an early response or another protocol error. Inspect command status before deciding whether to drain or reset the interface. For exclusive reads, inspect every response before interpreting the result as an armed reservation.

The source accepts responses only after their address handshake. A write response also requires the complete W burst. An unmatched response, early B or incorrect RLAST ends the window with status 5.

~~~systemverilog
  import axi_vip_pkg::*;
  task automatic example(axi_wide_source #(40,128,8) agent);
    axi_wide_seq #(40,128,8) seq=new();
    logic [7:0] bytes[$];
    logic [1:0] codes[$];
    bit [7:0] flags[$];
    if(!seq.command.append_burst(0,40'h10c,3,2,2,4,{},{})) return;
    seq.start(agent.sequencer);
    if(!seq.command.read_results(0,bytes,codes,flags)) return;
    foreach(flags[j]) if(!flags[j]) $display("byte %0d = %h",j,bytes[j]);
  endtask
~~~


Runtime qualification remains NOT_RUN.
