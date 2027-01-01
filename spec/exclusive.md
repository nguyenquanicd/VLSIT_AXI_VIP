# Wide AXI exclusive accesses

## Target setup

Set automatic_exclusive on axi_wide_if before target() starts or before releasing reset. Each reset epoch samples the setting once. The default leaves the existing manual response policy in charge. The same setting controls the interface behind axi_wide_target.

The target still publishes one request per read or assembled write. Return a reply for every published ticket, including a failed exclusive write. For managed requests, use request_t.write_permitted to gate the application write **before** updating any storage. Also suppress side effects for your own injected errors. For a UVM notice, the request is notice.value.

~~~systemverilog
function automatic bit allow_update(axi_bus_types_pkg::geometry #(48,256,12)::request_t q);
  return q.managed_exclusive && q.op.write_en && q.write_permitted && !q.malformed;
endfunction
~~~

The target converts successful response codes on managed exclusive reads and matching writes to EXOKAY. A failed exclusive write returns OKAY. Error responses and unknown codes pass through. Malformed requests return SLVERR. The responder supplies payloads and delays as usual.

Set `exclusive_granule_bytes` to model a target that monitors an aligned block around the exclusive access. See [configurable reservation granules](exclusive_granule.md) for the wide and compact responders.

In sparse mode, a configured [region can disable exclusive monitoring](mixed_regions.md#exclusive-monitor-support). A successful exclusive access in that window returns OKAY under ordinary read or write semantics.

## Reservation lifetime

* An exclusive AR replaces the current reservation for its full ID. The new reservation is vulnerable to interfering writes immediately. It becomes usable after the final successful R handshake. A read error or reset cancels it. A late response to a superseded ticket cannot arm its replacement.
* A completed AW and W assembly consumes the corresponding exclusive reservation. Address, ID, burst type, transfer size, length, protection, cache and region must match. QoS is independent. The policy treats numeric addresses across regions as possible aliases for invalidation.
* Each permitted write removes reservations touched by its asserted strobes. This includes narrow writes, unaligned INCR starts, FIXED and WRAP. Disabled lanes and failed exclusive writes leave other reservations intact. Invalidation occurs at write assembly, even if the application later injects a write error.
* Within a cycle the policy processes R completion, then AR capture, then assembled writes in AW order. A manager must wait for the exclusive read response before issuing its paired write. External writes outside this target are invisible to the monitor.

## UVM read-modify-write

~~~systemverilog
  import axi_vip_pkg::*;
  task automatic masked_update(axi_wide_source #(48,256,12) src);
    axi_wide_rmw_seq #(48,256,12) seq=new();
    seq.address=48'h1008; seq.id=12'h124;
    seq.size=2; seq.kind=1; seq.retries=3;
    seq.replacement='{8'h10,8'h21,8'h32,8'h43,8'h54,8'h65,8'h76,8'h87};
    seq.enabled='{1,0,1,0,0,1,0,1};
    seq.start(src.sequencer);
    $display("RMW status %0d attempts %0d",seq.status,seq.attempts);
  endtask
~~~

The replacement queue length determines the byte span. Align address to that length. Use 1, 2, 4, 8 or 16 beats of 2**size bytes, up to 128 bytes total. Select INCR or multi-beat WRAP. The optional enabled queue has one bit per byte in increasing address order. An empty mask enables every byte. Override updated_byte to compute results from the complete original queue. Each retry performs a new read and recomputes the enabled bytes.

The sequence allows other sequences between the read and write. Choose a distinct ID for each concurrent exclusive owner. budget applies separately to each window. history retains all submitted window objects and their response codes. attempts counts read attempts. original contains bytes from the most recent successful exclusive read when available.

Status zero requires an EXOKAY write. Statuses 1 through 5 use the [wide API](typed_uvm.md) definitions. Status 6 means the read did not grant exclusivity and the sequence issued no paired write. Status 7 means the write returned OKAY and the retry budget was exhausted. Transport errors stop the sequence.

This optional policy is stimulus. Runtime qualification with independent RTL is pending.

## Optional wide AXI sidebands

See [USER channels](user_channels.md) for independent widths, beat queues, exclusive retries and passive stall observations.

## Optional wide storage policy

The [sparse AXI responder](sparse_target.md) supplies replies, enforces region permissions and manages exclusive writes when sparse_mode is enabled. External reply handling remains the default.

## Sparse beat faults

See [Inject sparse AXI response errors by active byte and beat index](beat_faults.md). Runtime qualification remains NOT_RUN.

## Explicit operation ordering

See [Order AXI wide operations by explicit response dependencies](explicit_dependencies.md). Runtime qualification remains NOT_RUN.

## Success-dependent AXI operations

See [Skip AXI operations when required successful responses are missing](success_dependencies.md). Runtime qualification remains NOT_RUN.
