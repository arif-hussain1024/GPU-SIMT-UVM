//=============================================================================
// gpu_divergence_test.sv — Tests divergence, reconvergence, nested branches
//=============================================================================
class gpu_divergence_test extends gpu_base_test;
  `uvm_component_utils(gpu_divergence_test)

  function new(string name = "gpu_divergence_test", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  task run_phase(uvm_phase phase);
    gpu_divergent_branch_seq  div_seq;
    gpu_nested_divergence_seq nest_seq;
    gpu_barrier_sync_seq      bar_seq;
    gpu_shared_memory_seq     smem_seq;

    phase.raise_objection(this, "Divergence test running");

    // ---- Test 1: Simple divergence ----
    `uvm_info("TEST", "=== Simple Divergence Test ===", UVM_LOW)
    env.sb.reset_state();
    div_seq = gpu_divergent_branch_seq::type_id::create("div_seq");
    div_seq.start(env.prog_sqr);
    wait_for_completion();
    repeat (100) @(posedge obs_vif.mon_cb);

    // ---- Test 2: Nested divergence ----
    `uvm_info("TEST", "=== Nested Divergence Test ===", UVM_LOW)
    env.sb.reset_state();
    nest_seq = gpu_nested_divergence_seq::type_id::create("nest_seq");
    nest_seq.start(env.prog_sqr);
    wait_for_completion();
    repeat (100) @(posedge obs_vif.mon_cb);

    // ---- Test 3: Barrier sync ----
    `uvm_info("TEST", "=== Barrier Sync Test ===", UVM_LOW)
    env.sb.reset_state();
    bar_seq = gpu_barrier_sync_seq::type_id::create("bar_seq");
    bar_seq.start(env.prog_sqr);
    wait_for_completion();
    repeat (100) @(posedge obs_vif.mon_cb);

    // ---- Test 4: Shared memory with bank conflicts ----
    `uvm_info("TEST", "=== Shared Memory Bank Conflict Test ===", UVM_LOW)
    env.sb.reset_state();
    smem_seq = gpu_shared_memory_seq::type_id::create("smem_seq");
    smem_seq.start(env.prog_sqr);
    wait_for_completion();
    repeat (100) @(posedge obs_vif.mon_cb);

    phase.drop_objection(this, "Divergence test complete");
  endtask

endclass
