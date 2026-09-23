//=============================================================================
// gpu_coalescing_test.sv — Tests memory coalescing across patterns
//=============================================================================
class gpu_coalescing_test extends gpu_base_test;
  `uvm_component_utils(gpu_coalescing_test)

  function new(string name = "gpu_coalescing_test", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  task run_phase(uvm_phase phase);
    gpu_coalesced_load_seq   coal_seq;
    gpu_scattered_load_seq   scat_seq;
    gpu_partial_coalesce_seq part_seq;

    phase.raise_objection(this, "Coalescing test running");

    // Pre-load global memory for loads
    for (int i = 0; i < 64; i++) begin
      env.axi_drv.preload_mem(32'h1000 + i*4, 32'hDEAD_0000 + i);
      env.axi_drv.preload_mem(32'h2000 + i*256, 32'hBEEF_0000 + i);
      env.axi_drv.preload_mem(32'h3000 + i*4, 32'hCAFE_0000 + i);
    end

    // ---- Test 1: Fully coalesced loads ----
    `uvm_info("TEST", "=== Coalesced Load Test ===", UVM_LOW)
    env.sb.reset_state();
    for (int i = 0; i < 64; i++) begin
      env.sb.preload_gmem(32'h1000 + i*4, 32'hDEAD_0000 + i);
    end

    coal_seq = gpu_coalesced_load_seq::type_id::create("coal_seq");
    coal_seq.start(env.prog_sqr);
    wait_for_completion();
    repeat (100) @(posedge obs_vif.mon_cb);

    // ---- Test 2: Scattered loads ----
    `uvm_info("TEST", "=== Scattered Load Test ===", UVM_LOW)
    env.sb.reset_state();
    for (int i = 0; i < 64; i++) begin
      env.sb.preload_gmem(32'h2000 + i*256, 32'hBEEF_0000 + i);
    end

    scat_seq = gpu_scattered_load_seq::type_id::create("scat_seq");
    scat_seq.start(env.prog_sqr);
    wait_for_completion();
    repeat (100) @(posedge obs_vif.mon_cb);

    // ---- Test 3: Partial coalescing ----
    `uvm_info("TEST", "=== Partial Coalesce Test ===", UVM_LOW)
    env.sb.reset_state();
    for (int i = 0; i < 64; i++) begin
      env.sb.preload_gmem(32'h3000 + i*4, 32'hCAFE_0000 + i);
    end

    part_seq = gpu_partial_coalesce_seq::type_id::create("part_seq");
    part_seq.start(env.prog_sqr);
    wait_for_completion();
    repeat (100) @(posedge obs_vif.mon_cb);

    phase.drop_objection(this, "Coalescing test complete");
  endtask

endclass
