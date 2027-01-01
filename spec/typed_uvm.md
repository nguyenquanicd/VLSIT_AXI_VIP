# AXI parameterized UVM integration

AW, DW and IW select address, data and ID widths. Pre-size read beats. Optional attributes has one entry per operation and packs PROT, CACHE, QOS, REGION and exclusive. Empty attributes select zero sidebands. The direct task is issue_window_with_attributes. Inspect individual response codes for exclusive success. EXOKAY and OKAY both complete an exclusive request without a transport error. The default target policy delegates reservations and side effects to the application. Enable automatic_exclusive for per-ID reservation tracking and gate application writes with write_permitted.

Import uvm_pkg and select the same parameter tuple on the interface and UVM classes. Instantiate only the role owned by the testbench. Call the corresponding connection function during build. Connect dst.observed to a subscriber before traffic. Pass its original notice to supply or to an application-specific policy. The example sends one read and illustrates a zero-data response. The source and target can be used separately. Give only one consumer ownership of each captured and pending channel. Reset invalidates outstanding notices. A duplicate, stale or unrelated response handle returns zero.

Use command.budget to bound the entire window. Status 0 means completion, 1 invalid input, 2 response error, 3 timeout, 4 reset and 5 response association failure. Inspect status before consuming output. An interrupted window can have partial results.

## Byte ranges

Call command.append_bytes(wr,address,tag,bytes) before starting a sequence. Read placeholders set the length. Use a fresh command for a new window. Save the initial queue size and number of appended entries. After a successful read, command.read_bytes(first,count,bytes) extracts those entries in increasing byte order. Both helpers return a success bit. Data is placed in little-endian lanes and the helpers avoid accessing adjacent bytes.

The tag is the burst ID. The operations queue holds aligned INCR accesses. Full-width bursts split at 256 beats and 4 KiB page boundaries. Narrow accesses handle the edges. The optional final argument is a nonexclusive attributes record. Construct exclusive operations explicitly or use axi_wide_rmw_seq.

## Integration example

~~~systemverilog
typedef axi_vip_pkg::axi_wide_source #(48,256,12) source_t;
typedef axi_vip_pkg::axi_wide_target #(48,256,12) target_t;
typedef axi_vip_pkg::axi_wide_seq #(48,256,12) sequence_t;
typedef axi_bus_types_pkg::geometry #(48,256,12) geometry_t;
typedef virtual axi_wide_if #(48,256,12) bus_t;
source_t src;
target_t dst;
function void connect_source(uvm_component env,bus_t bus);
  uvm_config_db #(bus_t)::set(env,"src","vif",bus);
  src=source_t::type_id::create("src",env);
endfunction
function void connect_target(uvm_component env,bus_t bus);
  uvm_config_db #(bus_t)::set(env,"dst","vif",bus);
  dst=target_t::type_id::create("dst",env);
endfunction
task automatic send_read();
  sequence_t seq=new();
  geometry_t::operation_t op;
  geometry_t::attributes_t attr='0;
  op.address='h100; op.id=1; op.kind=1; op.size=5; op.write_en=0;
  repeat(4) op.beats.push_back('0);
  attr.qos=3; attr.prot=1;
  seq.command.operations.push_back(op);
  seq.command.attributes.push_back(attr);

  seq.start(src.sequencer);
endtask
function bit supply(target_t::notice_t notice);
  geometry_t::reply_t response;
  repeat(notice.value.op.beats.size()) response.data.push_back('0);
  response.delay_cycles=1;
  return dst.reply_to(notice,response);
endfunction
~~~

The example is a compilation reference. Runtime qualification is deferred.


## Wide AXI dependency scheduling

See [ordered windows](ordering.md) for overlapping accesses with different IDs.

## Wide exclusive transfers

See [reservation tracking, masked updates and retry outcomes](exclusive.md).

## UVM register layer

See [wide register access](registers.md) for map geometry, byte enables and error handling.

## Explicit prediction

See [passive register prediction](prediction.md) for wide monitor connections, byte handling and error filtering.

## Optional wide AXI sidebands

See [USER channels](user_channels.md) for independent widths, beat queues, exclusive retries and passive stall observations.

## Explicit byte bursts

See [Pack and unpack masked AXI byte payloads for explicit burst types](explicit_bursts.md). Runtime qualification remains NOT_RUN.

## AXI4-Lite pin links

See [AXI4-Lite](axi4_lite.md) for direct pin interfaces, ID reflection and the single-beat UVM sequence.
