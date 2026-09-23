//=============================================================================
// gpu_program_monitor.sv — Observes DUT execution events
//=============================================================================
class gpu_program_monitor extends uvm_monitor;
  `uvm_component_utils(gpu_program_monitor)

  virtual gpu_obs_if vif;

  // Analysis ports
  uvm_analysis_port #(gpu_program_seq_item) ap;

  function new(string name = "gpu_program_monitor", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    ap = new("ap", this);
    if (!uvm_config_db#(virtual gpu_obs_if)::get(this, "", "obs_vif", vif))
      `uvm_fatal("NOVIF", "No observation virtual interface found")
  endfunction

  task run_phase(uvm_phase phase);
    @(posedge vif.rst_n);

    forever begin
      @(posedge vif.mon_cb.writeback_valid);
      // Capture writeback event for scoreboard
      `uvm_info("MON", $sformatf("Writeback: warp=%0d pc=0x%02h op=%s mask=0x%01h",
        vif.mon_cb.current_warp_id, vif.mon_cb.current_pc,
        vif.mon_cb.current_decoded.opcode.name(), vif.mon_cb.current_active_mask),
        UVM_HIGH)
    end
  endtask

endclass
