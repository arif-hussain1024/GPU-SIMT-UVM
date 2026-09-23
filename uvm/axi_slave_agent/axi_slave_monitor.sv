//=============================================================================
// axi_slave_monitor.sv — Passively monitors AXI transactions
//=============================================================================
class axi_slave_monitor extends uvm_monitor;
  `uvm_component_utils(axi_slave_monitor)

  virtual gpu_axi_if vif;

  uvm_analysis_port #(axi_slave_seq_item) rd_ap;
  uvm_analysis_port #(axi_slave_seq_item) wr_ap;

  function new(string name = "axi_slave_monitor", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    rd_ap = new("rd_ap", this);
    wr_ap = new("wr_ap", this);
    if (!uvm_config_db#(virtual gpu_axi_if)::get(this, "", "axi_vif", vif))
      `uvm_fatal("NOVIF", "No AXI virtual interface found")
  endfunction

  task run_phase(uvm_phase phase);
    @(posedge vif.rst_n);

    fork
      monitor_reads();
      monitor_writes();
    join_none
  endtask

  task monitor_reads();
    forever begin
      axi_slave_seq_item txn;
      logic [gpu_pkg::AXI_ADDR_WIDTH-1:0] addr;

      // Wait for AR handshake
      @(vif.mon_cb);
      while (!(vif.mon_cb.arvalid && vif.mon_cb.arready)) @(vif.mon_cb);
      addr = vif.mon_cb.araddr;

      // Wait for R handshake
      @(vif.mon_cb);
      while (!(vif.mon_cb.rvalid && vif.mon_cb.rready)) @(vif.mon_cb);

      txn = axi_slave_seq_item::type_id::create("rd_txn");
      txn.txn_type = axi_slave_seq_item::AXI_READ;
      txn.addr     = addr;
      txn.data     = vif.mon_cb.rdata;
      txn.resp     = vif.mon_cb.rresp;

      rd_ap.write(txn);
      `uvm_info("AXI_MON", $sformatf("RD: %s", txn.convert2string()), UVM_HIGH)
    end
  endtask

  task monitor_writes();
    forever begin
      axi_slave_seq_item txn;
      logic [gpu_pkg::AXI_ADDR_WIDTH-1:0] addr;
      logic [gpu_pkg::AXI_DATA_WIDTH-1:0] data;

      // Wait for AW handshake
      @(vif.mon_cb);
      while (!(vif.mon_cb.awvalid && vif.mon_cb.awready)) @(vif.mon_cb);
      addr = vif.mon_cb.awaddr;

      // Wait for W handshake (may have already occurred)
      while (!(vif.mon_cb.wvalid && vif.mon_cb.wready)) @(vif.mon_cb);
      data = vif.mon_cb.wdata;

      // Wait for B handshake
      @(vif.mon_cb);
      while (!(vif.mon_cb.bvalid && vif.mon_cb.bready)) @(vif.mon_cb);

      txn = axi_slave_seq_item::type_id::create("wr_txn");
      txn.txn_type = axi_slave_seq_item::AXI_WRITE;
      txn.addr     = addr;
      txn.data     = data;
      txn.resp     = vif.mon_cb.bresp;

      wr_ap.write(txn);
      `uvm_info("AXI_MON", $sformatf("WR: %s", txn.convert2string()), UVM_HIGH)
    end
  endtask

endclass
