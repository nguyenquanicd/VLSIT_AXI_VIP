# AXI4 exclusive monitor granules

Set `exclusive_granule_bytes` on `axi_wide_if` or `axi_responder_if` before starting the responder or releasing reset. The responder samples the setting for each reset epoch. Valid settings are zero and powers of two from 1 to 128 bytes. Zero selects the interface's existing footprint behavior.

The configuration applies to the wide target with `automatic_exclusive` or `sparse_mode` enabled and to the compact target with `automatic_exclusive` enabled. A UVM target uses the setting on its bound interface.

For a legal exclusive access, the watch block is aligned to the larger of the configured granule and the byte count declared by the read burst. An accepted write to any asserted byte lane in that block invalidates the reservation, including a write from a different ID. Disabled byte lanes leave the reservation intact. For example, with a 64-byte granule and a four-byte exclusive read at address `0x1040`, a write with an asserted byte at `0x107C` invalidates the reservation. An asserted byte at `0x1080` is outside the block.

The granule affects interference detection. The read and write must still match the interface's existing exclusive attributes for a successful paired access. The managed wide responder checks external write interference at assembly. Independent external writes and application-side reply errors follow the [existing wide target policy](exclusive.md).

Protocol reference [Arm AMBA AXI and ACE Protocol Specification, IHI 0022H, A7.2](https://documentation-service.arm.com/static/602a9df190ee6824a1e02b98#page=98).
