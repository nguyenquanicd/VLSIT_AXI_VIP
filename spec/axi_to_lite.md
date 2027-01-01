# AXI4 burst conversion to AXI4-Lite

`axi_to_lite` connects the existing full AXI4 interface to the AXI4-Lite pin interface. The link uses one common clock, with reset clearing both directions. Use [axi_to_lite_async](async_link.md#asynchronous-axi4-to-axi4-lite-conversion) when the manager and subordinate have independent clocks. Set the full geometry with `AW`, `DW` and `IW`. Set the Lite geometry with `LAW`, `LDW` and `LIW`. The full data width must equal or exceed the 32- or 64-bit Lite data width. Optional Lite ID signals use ID zero and responses must reflect it.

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
| Narrow or unaligned first beat | Preserve the first address and map only byte lanes in the valid range |
| Write data and strobes | Map each lane to its downstream byte position, preserving sparse and zero strobes |
| Read data and response | Assemble one upstream data beat from its completed Lite reads and return the first error for that beat |
| Write response | Return one upstream B response with the first error across the original burst |

Read and write directions can progress independently. Each direction accepts one full burst at a time. The write direction has a one-beat W buffer, so W can arrive before AW. Downstream AW and W complete independently. Data, strobes and addresses remain stable until their handshakes. The bridge preserves AWID/BID and ARID/RID associations on the full side and asserts RLAST on the final upstream read beat. AXI USER sidebands have no corresponding Lite pins. Standard protection attributes are passed through.

The bridge locally rejects invalid widths, lengths, boundaries and out-of-range Lite addresses. It returns DECERR for each beat of a rejected read, and consumes the write beats of a rejected burst before returning DECERR. Invalid WLAST framing or byte strobes are reported as SLVERR. A later malformed write beat does not undo earlier translated writes. For a legal exclusive write, the converter consumes its data and returns OKAY without performing the write, which signals that the exclusive access failed. Exclusive reads return ordinary read responses.

Use the existing full AXI and Lite monitor paths on each side to observe complete and translated transactions. Runtime qualification is deferred.

[Arm IHI 0022H.c, AXI4 to AXI4-Lite conversion and protection](https://documentation-service.arm.com/static/602a9df190ee6824a1e02b98#page=123)
