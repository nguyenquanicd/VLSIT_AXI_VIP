// Expected constructor values only. No DUT behavior.
class axi_counterpart;
  static function bit matches(input axi_item item);
    return {item.addr, item.data, item.write} === 65'd3;
  endfunction
endclass
