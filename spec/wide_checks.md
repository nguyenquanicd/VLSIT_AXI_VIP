# Parameterized pin checks

Set the instance bit `strict_pins` before releasing reset. It defaults to zero. Reset or disabling checks aborts pending obligations.

```systemverilog
  logic clk,rst_n;
  axi_wide_if #(48,256,12,3,0,7,9,0) bus(clk,rst_n);
  initial bus.strict_pins=1;
```

All five channels retain VALID and payload across backpressure. Address checks include size, burst encoding, fixed length cap and WRAP alignment and length. Enabled USER fields participate in known and hold checks. Only strobed write bytes must be known. Read data is held without inferring a lane mask from ID. This check has no request scoreboard.

| Assertion | Trigger cover |
| --- | --- |
| a_wide_control | c_wide_control |
| a_wide_aw_payload | c_wide_aw_payload |
| a_wide_aw_hold | c_wide_aw_hold |
| a_wide_ar_payload | c_wide_ar_payload |
| a_wide_ar_hold | c_wide_ar_hold |
| a_wide_b_payload | c_wide_b_payload |
| a_wide_b_hold | c_wide_b_hold |
| a_wide_r_payload | c_wide_r_payload |
| a_wide_r_hold | c_wide_r_hold |
| a_wide_w_payload | c_wide_w_payload |
| a_wide_w_hold | c_wide_w_hold |

Covers count antecedent occurrences only. Runtime verification status is NOT_RUN.
