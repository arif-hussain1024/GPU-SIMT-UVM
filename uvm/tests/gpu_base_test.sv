//=============================================================================
// gpu_base_test.sv — Base test: environment setup, common infrastructure
//=============================================================================
class gpu_base_test extends uvm_test;
  `uvm_component_utils(gpu_base_test)

  gpu_env       env;
  virtual gpu_obs_if obs_vif;

  function new(string name = "gpu_base_test", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    env = gpu_env::type_id::create("env", this);

    if (!uvm_config_db#(virtual gpu_obs_if)::get(this, "", "obs_vif", obs_vif))
      `uvm_fatal("NOVIF", "No obs VIF in base test")
  endfunction

  function void end_of_elaboration_phase(uvm_phase phase);
    uvm_top.print_topology();
  endfunction

  // Common task: wait for core to halt or timeout
  task wait_for_completion(int timeout = 100000);
    int count = 0;
    while (!obs_vif.core_halted && count < timeout) begin
      @(posedge obs_vif.mon_cb);
      count++;
    end
    if (count >= timeout)
      `uvm_error("TEST", "Simulation timed out waiting for core halt!")
    else
      `uvm_info("TEST", $sformatf("Core halted after %0d cycles", count), UVM_LOW)
  endtask

  function void report_phase(uvm_phase phase);
    uvm_report_server svr = uvm_report_server::get_server();
    if (svr.get_severity_count(UVM_ERROR) > 0 || svr.get_severity_count(UVM_FATAL) > 0)
      `uvm_info("TEST", "*** TEST FAILED ***", UVM_NONE)
    else
      `uvm_info("TEST", "*** TEST PASSED ***", UVM_NONE)
  endfunction

endclass
