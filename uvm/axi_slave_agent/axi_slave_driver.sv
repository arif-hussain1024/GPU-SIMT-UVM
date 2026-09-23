//=============================================================================
// axi_slave_driver.sv — AXI4 slave responder with backing memory model
//=============================================================================
class axi_slave_driver extends uvm_driver #(axi_slave_seq_item);
  `uvm_component_utils(axi_slave_driver)

  virtual gpu_axi_if vif;

  // Backing memory model (associative array, word-addressed)
  logic [gpu_pkg::AXI_DATA_WIDTH-1:0] mem [logic [gpu_pkg::AXI_ADDR_WIDTH-1:0]];

  // Random response delay range
  int unsigned min_delay = 1;
  int unsigned max_delay = 5;

  function new(string name = "axi_slave_driver", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual gpu_axi_if)::get(this, "", "axi_vif", vif))
      `uvm_fatal("NOVIF", "No AXI virtual interface found")
  endfunction

  task run_phase(uvm_phase phase);
    // Initialize slave outputs
    vif.slv_cb.awready <= 1'b0;
    vif.slv_cb.wready  <= 1'b0;
    vif.slv_cb.bresp   <= 2'b00;
    vif.slv_cb.bvalid  <= 1'b0;
    vif.slv_cb.arready <= 1'b0;
    vif.slv_cb.rdata   <= '0;
    vif.slv_cb.rresp   <= 2'b00;
    vif.slv_cb.rlast   <= 1'b0;
    vif.slv_cb.rvalid  <= 1'b0;

    @(posedge vif.rst_n);

    fork
      handle_reads();
      handle_writes();
    join_none
  endtask

  // ---- Handle AXI Read Transactions ----
  task handle_reads();
    forever begin
      logic [gpu_pkg::AXI_ADDR_WIDTH-1:0] addr;

      // Wait for ARVALID
      @(vif.slv_cb);
      while (!vif.slv_cb.arvalid) @(vif.slv_cb);

      // Accept address
      addr = vif.slv_cb.araddr;
      vif.slv_cb.arready <= 1'b1;
      @(vif.slv_cb);
      vif.slv_cb.arready <= 1'b0;

      // Random response delay
      repeat ($urandom_range(min_delay, max_delay)) @(vif.slv_cb);

      // Drive read data
      vif.slv_cb.rdata  <= mem.exists(addr) ? mem[addr] : '0;
      vif.slv_cb.rresp  <= 2'b00;  // OKAY
      vif.slv_cb.rlast  <= 1'b1;
      vif.slv_cb.rvalid <= 1'b1;

      // Wait for RREADY
      @(vif.slv_cb);
      while (!vif.slv_cb.rready) @(vif.slv_cb);

      vif.slv_cb.rvalid <= 1'b0;
      vif.slv_cb.rlast  <= 1'b0;

      `uvm_info("AXI_SLV", $sformatf("READ  addr=0x%08h data=0x%08h", addr,
        mem.exists(addr) ? mem[addr] : '0), UVM_HIGH)
    end
  endtask

  // ---- Handle AXI Write Transactions ----
  task handle_writes();
    forever begin
      logic [gpu_pkg::AXI_ADDR_WIDTH-1:0] addr;
      logic [gpu_pkg::AXI_DATA_WIDTH-1:0] data;

      // Wait for AWVALID or WVALID (can arrive in any order)
      fork
        begin // Address channel
          @(vif.slv_cb);
          while (!vif.slv_cb.awvalid) @(vif.slv_cb);
          addr = vif.slv_cb.awaddr;
          vif.slv_cb.awready <= 1'b1;
          @(vif.slv_cb);
          vif.slv_cb.awready <= 1'b0;
        end
        begin // Data channel
          @(vif.slv_cb);
          while (!vif.slv_cb.wvalid) @(vif.slv_cb);
          data = vif.slv_cb.wdata;
          vif.slv_cb.wready <= 1'b1;
          @(vif.slv_cb);
          vif.slv_cb.wready <= 1'b0;
        end
      join

      // Store data
      mem[addr] = data;

      // Random response delay
      repeat ($urandom_range(min_delay, max_delay)) @(vif.slv_cb);

      // Send write response
      vif.slv_cb.bresp  <= 2'b00;  // OKAY
      vif.slv_cb.bvalid <= 1'b1;

      @(vif.slv_cb);
      while (!vif.slv_cb.bready) @(vif.slv_cb);

      vif.slv_cb.bvalid <= 1'b0;

      `uvm_info("AXI_SLV", $sformatf("WRITE addr=0x%08h data=0x%08h", addr, data), UVM_HIGH)
    end
  endtask

  // ---- Pre-load memory for test setup ----
  function void preload_mem(logic [gpu_pkg::AXI_ADDR_WIDTH-1:0] addr,
                            logic [gpu_pkg::AXI_DATA_WIDTH-1:0] data);
    mem[addr] = data;
  endfunction

endclass
