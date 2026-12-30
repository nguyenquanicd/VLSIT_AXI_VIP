class axi_seq extends uvm_sequence #(axi_item);
  `uvm_object_utils(axi_seq)
  axi_item transaction;
  function new(string name="axi_seq"); super.new(name); endfunction
  task body();
    if(transaction==null) transaction=axi_item::type_id::create("transaction");
    start_item(transaction); finish_item(transaction);
  endtask
endclass
