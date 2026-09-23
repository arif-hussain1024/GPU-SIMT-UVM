//=============================================================================
// gpu_program_driver.sv — Writes instructions into DUT instruction memory
//=============================================================================
class gpu_program_driver extends uvm_driver #(gpu_program_seq_item);
  `uvm_component_utils(gpu_program_driver)

  virtual gpu_imem_if vif;

  function new(string name = "gpu_program_driver", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual gpu_imem_if)::get(this, "", "imem_vif", vif))
      `uvm_fatal("NOVIF", "No IMEM virtual interface found")
  endfunction

  task run_phase(uvm_phase phase);
    gpu_program_seq_item item;

    // Initialize outputs
    vif.wen   = 1'b0;
    vif.waddr = '0;
    vif.wdata = '0;

    // Wait for reset
    @(posedge vif.rst_n);
    repeat (2) @(posedge vif.clk);

    forever begin
      seq_item_port.get_next_item(item);
      drive_program(item);
      seq_item_port.item_done();
    end
  endtask

  task drive_program(gpu_program_seq_item item);
    `uvm_info("DRV", $sformatf("Loading %0d instructions", item.num_instructions), UVM_MEDIUM)

    for (int i = 0; i < item.num_instructions; i++) begin
      @(posedge vif.clk);
      vif.wen   <= 1'b1;
      vif.waddr <= i[gpu_pkg::IMEM_ADDR_WIDTH-1:0];
      vif.wdata <= item.instructions[i];
    end

    @(posedge vif.clk);
    vif.wen <= 1'b0;

    `uvm_info("DRV", "Program loaded", UVM_MEDIUM)
  endtask

endclass
