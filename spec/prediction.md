# Passive register prediction

Create the monitor, feed and uvm_reg_predictor during build. Call this example from connect_phase with a locked, byte-addressed little-endian map. The last parameter of the feed and adapter must match the map width in bytes. The example uses a 4-byte map and a 128-bit interface. A passive connection does not require a source sequencer. If a frontdoor also uses the map, keep auto prediction disabled to avoid double updates.

~~~systemverilog
  import axi_vip_pkg::*;
  typedef axi_wide_monitor #(40,128,8) monitor_t;
  typedef axi_wide_reg_feed #(40,128,8,4) feed_t;
  typedef axi_wide_reg_adapter #(40,128,8,4) adapter_t;
  typedef uvm_reg_predictor #(axi_reg_sample) predictor_t;
  function automatic void connect_prediction(uvm_reg_map regs,monitor_t mon,
      feed_t feed,predictor_t pred);
    adapter_t adapter=new();
    regs.set_auto_predict(0);
    pred.map=regs;
    pred.adapter=adapter;
    mon.transfers.connect(feed.analysis_export);
    feed.accesses.connect(pred.bus_in);
  endfunction
~~~

## Wide AXI monitor

Create axi_wide_monitor with AW, DW and IW matching axi_wide_if. Assign mon.vif before build or set its vif configuration entry with the corresponding virtual interface type. The component samples the five channels on the passive clocking block and drives no pins.

The transfers port emits a fresh axi_wide_transfer at B completion or the end of an R burst. The monitor pairs W in address order, including W accepted ahead of AW. Separate per-ID queues allow read interleaving and out-of-order completion across IDs. Responses are consumed before new requests on the same edge. Each record includes the operation, attributes, physical lane masks, FIXED, INCR or WRAP beat addresses, observed LAST flags and sample counters. The last queue length gives the number of observed data beats. The op.beats queue includes placeholders for missing data.

The monitor holds an objection while work remains. outstanding_ap counts open transactions plus individual W beats awaiting an address. Sampled reset publishes unfinished records as aborted. Unassociated responses are orphan records. Missing or early LAST marks the transaction malformed and ends it at the expected or observed boundary, whichever arrives first. Reset after framing errors to reestablish ordering.

decode_limit defaults to 200000 sample clocks, measured from the earliest accepted channel for each pending transaction. Zero disables expiry. An expired head flushes all pending work with expired set and suspends decoding until sampled reset. waiting_for_reset indicates this condition. This avoids assigning late responses to new requests.

The feed consumes completed bursts in response order. Read errors suppress the affected beats. A failed B response suppresses the entire write. Exclusive writes require EXOKAY to update the mirror. The feed applies WSTRB on writes and the addressed lanes on reads. For simultaneous completions B is processed before R. If the target commits overlapping accesses in another order, use target-specific ordering information for prediction.

## Address and byte handling

The feed splits physical beats into aligned register words in increasing address order. Each accesses publication contains one operation with map-relative lane numbers and an absolute byte address. Empty slices are skipped. Unknown enabled bytes suppress that slice. Disabled bytes are zero with their byte enables clear. published counts emitted words, partial counts partially enabled slices and rejected counts discarded observations or slices.

UVM field prediction assumes a field is enabled as a unit. For sparse transfers use byte enables only when they cover whole fields and the register model implements the intended access semantics. Set full_words_only before traffic to suppress partial slices for maps that cannot predict them. Avoid whole-register read comparisons on partial reads. For registers spanning multiple map words, use the predictor only if each register operation supplies all required words without competing accesses. Reset any partially assembled register predictions in the environment when resetting the DUT.

The feed observes bus completions. Device-specific read side effects, alias handling and internal state changes require the corresponding register model. Functional qualification is pending.

## Optional wide AXI sidebands

See [USER channels](user_channels.md) for independent widths, beat queues, exclusive retries and passive stall observations.
