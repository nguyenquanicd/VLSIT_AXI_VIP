# Strided AXI transfers

Use append_rows with direction, initial address, signed byte stride, bytes per row, ID, flattened payload, enables and optional attributes. Payload must contain a positive whole number of rows. Supply placeholders and an empty mask for reads. A write mask must be empty or match the entire payload. Each row uses append_bytes and may split into several aligned INCR operations at narrow ends, 4 KiB boundaries or the maximum burst length. Disabled bytes clear WSTRB and their data lanes. Even an entirely disabled beat remains in its burst.

Rows share one ID. Stride zero repeats the row and a negative stride descends between rows. Byte order inside each row stays ascending. Exclusive attributes are rejected. Invalid rows leave the command unchanged. Use the [ordering policy](ordering.md) for dependencies with other operations. Record the first operation index before appending and call unpack_burst on each resulting read operation in order.

The example writes two 48-byte rows, both crossing page boundaries.

~~~systemverilog
  import axi_vip_pkg::*;
  task automatic example(axi_wide_source #(40,128,8,4,8,4,4,8) src);
    axi_wide_seq #(40,128,8,4,8,4,4,8) s=new();
    logic [7:0] payload[$];
    bit enabled[$];
    repeat(96) begin enabled.push_back(payload.size()%3!=0); payload.push_back(payload.size()); end
    if(!s.command.append_rows(1,40'h1ff8,-4096,48,3,payload,enabled)) return;
    s.start(src.sequencer);
  endtask
~~~


Runtime qualification remains NOT_RUN.
