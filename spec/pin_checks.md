# Pin checker inventory

The [requirements table](requirements.csv) lists the concurrent assertions and cover properties in the [base checker](../hdl/axi_checker.sv). Each row includes the property label, expression and disable condition. The first two columns retain the original baseline IDs and kinds. Status records runtime execution only. All entries remain NOT_RUN.

Enable the additional checks before releasing reset by setting the checker instance's strict_pins bit to one. For a base interface instance named bus use the following in the surrounding testbench.

~~~systemverilog
initial bus.u_checker.strict_pins = 1'b1;
~~~

Leave the bit clear for the original configuration and intentional fault injection. All properties sample on the rising reference clock. A trigger cover counts opportunities for a conditional check. It cannot establish successful completion of the consequent. These properties apply to the base interface instance. Compile-time alternatives and wide interfaces need their own signal mappings.

Check 32-bit port metadata, the five handshake pairs and enabled write bytes. Unstrobed WDATA bytes may be unknown.

| Additional assertion | Trigger | Required result |
|---|---|---|
| a_axi_handshake | `(1)` | Same sample `(!$isunknown({awvalid,awready,wvalid,wready,bvalid,bready,arvalid,arready,rvalid,rready}))` |
| a_axi_aw_control | `(awvalid)` | Same sample `(!$isunknown({awaddr,awid,awsize,awlen,awburst,awlock,awprot,awcache,awregion,awqos}) && awsize<=2)` |
| a_axi_ar_control | `(arvalid)` | Same sample `(!$isunknown({araddr,arid,arsize,arlen,arburst,arlock,arprot,arcache,arregion,arqos}) && arsize<=2 && arburst!=3)` |
| a_axi_write_lanes | `(wvalid)` | Same sample `(!$isunknown({wlast,wstrb}) && !$isunknown(wdata & {{8{wstrb[3]}},{8{wstrb[2]}},{8{wstrb[1]}},{8{wstrb[0]}}}))` |
| a_axi_response_b | `(bvalid)` | Same sample `(!$isunknown({bid,bresp}))` |
| a_axi_response_r | `(rvalid)` | Same sample `(!$isunknown({rid,rresp,rlast}))` |
