`include "axi_defines.svh"
package axi_chk_pkg;
  timeunit 1ns; timeprecision 1ps;
  localparam string CHECK_ID = `AXI_VIP_CHECK_ID;
  localparam string FAULT_ID="AXI_RESERVED_BURST";
endpackage
