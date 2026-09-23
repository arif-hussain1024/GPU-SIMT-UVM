//=============================================================================
// axi_slave_seq_item.sv — AXI transaction item
//=============================================================================
class axi_slave_seq_item extends uvm_sequence_item;
  `uvm_object_utils(axi_slave_seq_item)

  // Transaction type
  typedef enum {AXI_READ, AXI_WRITE} axi_txn_type_t;

  rand axi_txn_type_t txn_type;
  rand logic [gpu_pkg::AXI_ADDR_WIDTH-1:0] addr;
  rand logic [gpu_pkg::AXI_DATA_WIDTH-1:0] data;
  rand logic [1:0]                         resp;

  // Response delay (cycles)
  rand int unsigned resp_delay;

  constraint c_resp {
    resp == 2'b00;  // OKAY
  }

  constraint c_delay {
    resp_delay inside {[0:10]};
  }

  function new(string name = "axi_slave_seq_item");
    super.new(name);
  endfunction

  function string convert2string();
    return $sformatf("%s addr=0x%08h data=0x%08h resp=%0d delay=%0d",
      txn_type.name(), addr, data, resp, resp_delay);
  endfunction

endclass
