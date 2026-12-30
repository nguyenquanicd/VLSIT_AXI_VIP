module axi_item_test;
  timeunit 1ns; timeprecision 1ps;
  import axi_vip_pkg::*;
  initial begin
    axi_item item;
    item=new();
    if ({item.addr, item.data, item.write} !== 65'd3)
      $fatal(1,"Default request changed");
  end
endmodule
