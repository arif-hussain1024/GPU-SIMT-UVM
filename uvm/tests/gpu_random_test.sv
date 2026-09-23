//=============================================================================
// gpu_random_test.sv — Constrained-random test for coverage closure
//=============================================================================
class gpu_random_test extends gpu_base_test;
  `uvm_component_utils(gpu_random_test)

  int unsigned num_iterations = 20;

  function new(string name = "gpu_random_test", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    // Allow override from command line: +NUM_ITER=50
    void'(uvm_config_db#(int)::get(this, "", "num_iterations", num_iterations));
  endfunction

  task run_phase(uvm_phase phase);
    phase.raise_objection(this, "Random test running");

    // Pre-load some global memory
    for (int i = 0; i < 256; i++) begin
      env.axi_drv.preload_mem(32'h1000 + i*4, $urandom());
    end

    for (int iter = 0; iter < num_iterations; iter++) begin
      gpu_random_program_seq rand_seq;

      `uvm_info("TEST", $sformatf("=== Random Iteration %0d/%0d ===", iter+1, num_iterations), UVM_LOW)

      env.sb.reset_state();
      // Sync reference global memory
      foreach (env.axi_drv.mem[addr])
        env.sb.preload_gmem(addr, env.axi_drv.mem[addr]);

      rand_seq = gpu_random_program_seq::type_id::create($sformatf("rand_seq_%0d", iter));
      if (!rand_seq.randomize())
        `uvm_error("TEST", "Failed to randomize program")

      rand_seq.start(env.prog_sqr);
      wait_for_completion(200000);
      repeat (200) @(posedge obs_vif.mon_cb);
    end

    phase.drop_objection(this, "Random test complete");
  endtask

endclass
