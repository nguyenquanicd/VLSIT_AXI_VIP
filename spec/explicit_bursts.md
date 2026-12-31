# Explicit byte payloads for wide AXI

Call axi_wide_item.append_burst to append a single operation to a typed window. Use append_bytes instead when automatic splitting is desired. Both the new planner and the wide interface use geometry::legal_operation and geometry::operation_lanes. A rejected request returns zero and leaves the window unchanged.

* Supply kind 0 for FIXED, 1 for INCR, 2 for WRAP. size is AxSIZE, count is the actual beat count. The planner checks bus width, page limits, FIXED length, WRAP length and alignment. Exclusive attributes also require alignment to the entire span and a power-of-two count of up to 16 beats totaling at most 128 bytes.
* For writes, supply one byte for each legal lane in beat order and ascending lane order within a beat. At address 3 with four-byte transfers, a two-beat FIXED takes two bytes and a two-beat INCR takes five. A WRAP payload follows the starting address around the wrap region. The optional enable queue is empty or has one flag per byte. Disabled bytes still consume positions and produce zero strobes.
* For reads pass empty byte and enable queues. Supply attributes followed by optional AWUSER, ARUSER and per-beat WUSER. Leave unused address fields zero. Use operations[index] to inspect BUSER, RUSER and raw responses.
* unpack_burst(index,bytes,codes) accepts complete read operations in windows with status 0 or 2. It repeats each RRESP for every extracted byte of that beat. Check codes before using the bytes. A successful extraction alone conveys no bus success guarantee.

For the overlapping write and read below enable [order_overlaps](ordering.md) before issue if the read must follow the write. The four beats start at 0x10C, 0x100, 0x104 and 0x108.

~~~systemverilog
  import axi_vip_pkg::*;
  task automatic example(axi_wide_source #(40,128,8,4,8,4,4,8) src);
    axi_wide_seq #(40,128,8,4,8,4,4,8) s=new();
    logic [7:0] payload[$],captured[$],users[$];
    bit enabled[$];
    logic [1:0] responses[$];
    for(int i=0;i<16;i++) begin
      payload.push_back(i); enabled.push_back(i!=5);
    end
    users='{8'h11,8'h12,8'h13,8'h14};
    if(!s.command.append_burst(1,40'h10c,3,2,2,4,payload,enabled,'0,4'ha,0,users)) return;
    if(!s.command.append_burst(0,40'h10c,7,2,2,4,{},{} ,'0,0,4'hb)) return;
    s.start(src.sequencer);
    if(!s.command.unpack_burst(1,captured,responses)) return;
  endtask
~~~


Runtime qualification remains NOT_RUN.

## Strided spans

See [Plan masked AXI rows across page boundaries with signed strides](strided_rows.md). Runtime qualification remains NOT_RUN.

## Partial burst results

See [Extract partial AXI read results and reject responses before their prerequisites](partial_bursts.md). Runtime qualification remains NOT_RUN.
