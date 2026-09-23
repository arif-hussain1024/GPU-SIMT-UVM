//=============================================================================
// gpu_test_pkg.sv — Package importing all UVM components
//=============================================================================
package gpu_test_pkg;

  import uvm_pkg::*;
  `include "uvm_macros.svh"

  import gpu_pkg::*;

  // Analysis imp declaration (must be before scoreboard)
  `uvm_analysis_imp_decl(_wr)

  // GPU Program Agent
  `include "gpu_program_agent/gpu_program_seq_item.sv"
  `include "gpu_program_agent/gpu_program_sequencer.sv"
  `include "gpu_program_agent/gpu_program_driver.sv"
  `include "gpu_program_agent/gpu_program_monitor.sv"

  // AXI Slave Agent
  `include "axi_slave_agent/axi_slave_seq_item.sv"
  `include "axi_slave_agent/axi_slave_sequencer.sv"
  `include "axi_slave_agent/axi_slave_driver.sv"
  `include "axi_slave_agent/axi_slave_monitor.sv"

  // Scoreboard and Coverage
  `include "gpu_scoreboard.sv"
  `include "gpu_coverage.sv"

  // Environment
  `include "gpu_env.sv"

  // Sequences
  `include "sequences/gpu_base_seq.sv"
  `include "sequences/gpu_arithmetic_seq.sv"
  `include "sequences/gpu_coalesced_load_seq.sv"
  `include "sequences/gpu_scattered_load_seq.sv"
  `include "sequences/gpu_partial_coalesce_seq.sv"
  `include "sequences/gpu_divergent_branch_seq.sv"
  `include "sequences/gpu_nested_divergence_seq.sv"
  `include "sequences/gpu_shared_memory_seq.sv"
  `include "sequences/gpu_barrier_sync_seq.sv"
  `include "sequences/gpu_latency_hiding_seq.sv"
  `include "sequences/gpu_random_program_seq.sv"

  // Tests
  `include "tests/gpu_base_test.sv"
  `include "tests/gpu_smoke_test.sv"
  `include "tests/gpu_coalescing_test.sv"
  `include "tests/gpu_divergence_test.sv"
  `include "tests/gpu_random_test.sv"

endpackage
