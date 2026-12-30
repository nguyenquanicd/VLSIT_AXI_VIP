class axi_st_test_base;
  static function void check_defaults();
    axi_item item=new();
    if (!axi_counterpart::matches(item)) $fatal(1,"Default request changed");
  endfunction
endclass
