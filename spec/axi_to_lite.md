# AXI4 burst conversion to AXI4-Lite

`axi_to_lite` connects the existing full AXI4 interface to the AXI4-Lite pin interface. The link uses one common clock, with reset clearing both directions. Use [axi_to_lite_async](async_link.md#asynchronous-axi4-to-axi4-lite-conversion) when the manager and subordinate have independent clocks. Set the full geometry with `AW`, `DW` and `IW`. Set the Lite geometry with `LAW`, `LDW` and `LIW`. The full interface supports power-of-two data widths from 8 through 1024 bits. The Lite interface supports 32 or 64 bits. Optional Lite ID signals use ID zero and responses must reflect it.

~~~systemverilog
axi_wide_if #(32,128,4) manager_bus(clk,rst_n);
axi_lite_if #(32,32) target_pins(clk,rst_n);
axi_to_lite #(.AW(32),.DW(128),.IW(4),.LAW(32),.LDW(32))
  bridge(manager_bus,target_pins);
~~~

| Full AXI property | Lite conversion |
| --- | --- |
| FIXED burst | Each upstream beat uses the original address |
| INCR burst | The first beat uses the original address, then advances through aligned beat boundaries |
| WRAP burst | The address advances within the aligned wrap window |
| Full beat wider than Lite | Split each beat at Lite word boundaries |
| Full beat narrower than Lite | Select the Lite lanes from the beat address and widen the data path |
| Narrow or unaligned first beat | Map only byte lanes in the valid range. The address policy is configurable. |
| Write data and strobes | Map each lane to its downstream byte position, preserving sparse and zero strobes |
| Read data and response | Assemble one upstream data beat from its completed Lite reads and return the first error for that beat |
| Write response | Return one upstream B response with the first error across the original burst |

Read and write directions can progress independently. Each direction accepts one full burst at a time. The write direction has a one-beat W buffer, so W can arrive before AW. Downstream AW and W complete independently. Data, strobes and addresses remain stable until their handshakes. The bridge preserves AWID/BID and ARID/RID associations on the full side and asserts RLAST on the final upstream read beat. AXI USER sidebands have no corresponding Lite pins. Standard protection attributes are passed through.

The bridge locally rejects invalid widths, lengths, boundaries and out-of-range Lite addresses. It returns DECERR for each beat of a rejected read, and consumes the write beats of a rejected burst before returning DECERR. Invalid WLAST framing or byte strobes are reported as SLVERR. A later malformed write beat does not undo earlier translated writes. For a legal exclusive write, the converter consumes its data and returns OKAY without performing the write, which signals that the exclusive access failed. Exclusive reads return ordinary read responses.

## Peripheral address windows

Set `TRANSLATE_ADDRESS=1` to present a region of the AXI address space in the subordinate's local AXI4-Lite address space. Configure the inclusive `FULL_BASE`, exclusive `FULL_LIMIT` and `LITE_BASE`. The subordinate sees `LITE_BASE + (address - FULL_BASE)`. With the default translation setting disabled, the bridge keeps its existing address path and Lite width checks.

~~~systemverilog
axi_wide_if #(40,128,4) manager_bus(clk,rst_n);
axi_lite_if #(12,32) peripheral_bus(clk,rst_n);
axi_to_lite #(
  .AW(40), .DW(128), .IW(4), .LAW(12), .LDW(32),
  .TRANSLATE_ADDRESS(1), .FULL_BASE(40'h0080000000),
  .FULL_LIMIT(41'h0080001000), .LITE_BASE(12'h000)
) bridge(manager_bus,peripheral_bus);
~~~

The example maps the host's 4 KiB window at 0x80000000 to Lite addresses 0x000–0xFFF. Align both ends of the upstream window and the Lite base to a downstream word so that widened or aligned Lite accesses stay inside the mapping. The translated region must fit in the Lite address width.

Before issuing any Lite request, the bridge checks the full byte range of the original FIXED, INCR or WRAP burst against the window. This includes the full wrap region even when the first beat starts partway around it. An out-of-window burst receives local DECERR with the original upstream ID and normal completion framing. The original AXI addresses still determine the 4 KiB boundary, burst progression and source byte lanes. Translation affects the dispatched Lite address, including when `ALIGN_LITE_ADDRESSES` is enabled.

Use the same parameters on `axi_to_lite_async` and `axi_lite_width_adapter` for independent clocks or native Lite traffic. On the native adapter, FULL_BASE and FULL_LIMIT use the upstream Lite address width.

## Widening to a Lite data bus

A full interface with an 8-, 16- or 32-bit data bus can target a wider Lite interface. The converter uses each beat's byte addresses to select the destination byte lanes. For example, a 32-bit write at byte address `0x104` on a 64-bit Lite target issues AW at `0x100`, with data in `WDATA[63:32]` and the active strobes in `WSTRB[7:4]`. The corresponding read selects the same upper four bytes and returns them in the 32-bit upstream beat. Disabled byte lanes remain disabled on writes. Narrow or unaligned accesses select only the source lanes in the valid byte interval.

`ALIGN_LITE_ADDRESSES` defaults to one when widening, and zero otherwise. Set it to one to expose only natural Lite word addresses, or zero to retain the byte address of the first requested lane. The internal lane mapping and address-range checks are the same in both modes. On a widened read the downstream side performs a full Lite word access. Adjacent upstream beats are treated separately even if they address the same downstream word, so multiple beats can each trigger a read of that word.

## Native AXI4-Lite width conversion

Use `axi_lite_width_adapter` for a native 32-bit or 64-bit Lite manager connected to a 32-bit or 64-bit Lite subordinate. Set `UAW`, `UDW`, `UIW` for the manager-facing interface and `DAW`, `DDW`, `DIW` for the subordinate-facing interface. It projects each request onto one full AXI beat internally and reuses the same byte conversion and response rules. The adapter preserves reflected IDs on the manager-facing side, issuing ID zero when the downstream ID wires are present.

Use the common clock on both interfaces when `ASYNC=0`. With `ASYNC=1`, the adapter crosses the converted Lite channels and exports `upstream_link_rst_n` and `downstream_link_rst_n` for endpoint reset coordination. The channel depths and synchronizer settings match [the asynchronous link](async_link.md).

~~~systemverilog
axi_lite_if #(24,32,3) manager_pins(src_clk,src_rst_n);
axi_lite_if #(24,64) target_pins(dst_clk,dst_rst_n);
wire manager_link_rst_n,target_link_rst_n;

axi_lite_width_adapter #(.UAW(24),.UDW(32),.UIW(3),.DAW(24),.DDW(64),.ASYNC(1))
  adapter(manager_pins,target_pins,manager_link_rst_n,target_link_rst_n);
~~~

Use the existing full AXI and Lite monitor paths on each side to observe complete and translated transactions. Runtime qualification is deferred.

[Arm IHI 0022H.c, AXI4 to AXI4-Lite conversion and protection](https://documentation-service.arm.com/static/602a9df190ee6824a1e02b98#page=123)
