//=============================================================================
// gpu_smoke_test.sv — Basic smoke test with ALU-only program
//=============================================================================
class gpu_smoke_test extends gpu_base_test;
  `uvm_component_utils(gpu_smoke_test)

  function new(string name = "gpu_smoke_test", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  task run_phase(uvm_phase phase);
    gpu_arithmetic_seq arith_seq;

    phase.raise_objection(this, "Smoke test running");

    arith_seq = gpu_arithmetic_seq::type_id::create("arith_seq");

    // Reset scoreboard
    env.sb.reset_state();

    // Run arithmetic sequence
    `uvm_info("TEST", "Running arithmetic smoke test", UVM_LOW)
    arith_seq.start(env.prog_sqr);

    // Wait for completion
    wait_for_completion();

    // Allow drain time
    repeat (100) @(posedge obs_vif.mon_cb);

    phase.drop_objection(this, "Smoke test complete");
  endtask

endclass
