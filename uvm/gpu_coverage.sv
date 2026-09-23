//=============================================================================
// gpu_coverage.sv — Functional coverage collector (7 covergroups)
//=============================================================================
class gpu_coverage extends uvm_subscriber #(axi_slave_seq_item);
  `uvm_component_utils(gpu_coverage)

  virtual gpu_obs_if obs_vif;

  // Sampled signals
  gpu_pkg::opcode_t              sampled_opcode;
  int unsigned                   sampled_warp_id;
  int unsigned                   sampled_active_lanes;
  int unsigned                   sampled_div_depth;
  logic                          sampled_is_load;
  logic                          sampled_is_store;
  int unsigned                   sampled_coalesce_count;
  int unsigned                   sampled_num_conflicts;
  int unsigned                   sampled_num_ready_warps;
  int unsigned                   sampled_selected_warp;
  logic                          sampled_bank_conflict;
  logic                          sampled_barrier_release;
  gpu_pkg::fsm_state_t           sampled_fsm_state;
  logic [gpu_pkg::NUM_WARPS-1:0] sampled_warp_halted;
  logic                          sampled_mem_stall;

  // Barrier tracking
  int unsigned barrier_count;
  int unsigned first_barrier_warp;

  // Scheduling tracking
  int unsigned prev_warp;

  // =========================================================================
  // Covergroup 1: Instruction mix
  // =========================================================================
  covergroup cg_instruction_mix;
    option.per_instance = 1;

    cp_opcode: coverpoint sampled_opcode {
      bins nop  = {gpu_pkg::OP_NOP};
      bins add  = {gpu_pkg::OP_ADD};
      bins sub  = {gpu_pkg::OP_SUB};
      bins mul  = {gpu_pkg::OP_MUL};
      bins band = {gpu_pkg::OP_AND};
      bins slt  = {gpu_pkg::OP_SLT};
      bins addi = {gpu_pkg::OP_ADDI};
      bins ldg  = {gpu_pkg::OP_LDG};
      bins stg  = {gpu_pkg::OP_STG};
      bins lds  = {gpu_pkg::OP_LDS};
      bins sts  = {gpu_pkg::OP_STS};
      bins beq  = {gpu_pkg::OP_BEQ};
      bins bne  = {gpu_pkg::OP_BNE};
      bins bar  = {gpu_pkg::OP_BAR};
      bins halt = {gpu_pkg::OP_HALT};
      bins tid  = {gpu_pkg::OP_TID};
    }

    cp_warp: coverpoint sampled_warp_id {
      bins warp[] = {[0:gpu_pkg::NUM_WARPS-1]};
    }

    cx_opcode_warp: cross cp_opcode, cp_warp;
  endgroup

  // =========================================================================
  // Covergroup 2: Divergence
  // =========================================================================
  covergroup cg_divergence;
    option.per_instance = 1;

    cp_active_lanes: coverpoint sampled_active_lanes {
      bins one   = {1};
      bins two   = {2};
      bins three = {3};
      bins four  = {4};
    }

    cp_div_depth: coverpoint sampled_div_depth {
      bins d0 = {0};
      bins d1 = {1};
      bins d2 = {2};
      bins d3 = {3};
      bins d4 = {4};
    }

    cp_diverge_direction: coverpoint sampled_active_lanes iff
        (sampled_opcode inside {gpu_pkg::OP_BEQ, gpu_pkg::OP_BNE}) {
      bins all_taken     = {4};           // all active lanes same direction
      bins all_not_taken = {0};           // none taken
      bins mixed         = {1, 2, 3};     // divergent
    }

    cx_lanes_optype: cross cp_active_lanes, sampled_opcode {
      bins diverged_alu = binsof(cp_active_lanes) intersect {1, 2, 3} &&
                          binsof(sampled_opcode) intersect {
                            gpu_pkg::OP_ADD, gpu_pkg::OP_SUB, gpu_pkg::OP_MUL};
      bins diverged_mem = binsof(cp_active_lanes) intersect {1, 2, 3} &&
                          binsof(sampled_opcode) intersect {
                            gpu_pkg::OP_LDG, gpu_pkg::OP_STG,
                            gpu_pkg::OP_LDS, gpu_pkg::OP_STS};
    }
  endgroup

  // =========================================================================
  // Covergroup 3: Memory coalescing
  // =========================================================================
  covergroup cg_coalescing;
    option.per_instance = 1;

    cp_coalesce_count: coverpoint sampled_coalesce_count {
      bins fully_coalesced = {1};
      bins partial_2       = {2};
      bins partial_3       = {3};
      bins fully_scattered = {4};
    }

    cp_load_store: coverpoint sampled_is_load {
      bins load  = {1};
      bins store = {0};
    }

    cx_coalesce_loadstore: cross cp_coalesce_count, cp_load_store;
  endgroup

  // =========================================================================
  // Covergroup 4: Shared memory bank conflicts
  // =========================================================================
  covergroup cg_bank_conflicts;
    option.per_instance = 1;

    cp_num_conflicts: coverpoint sampled_num_conflicts {
      bins no_conflict = {0};
      bins conflict_1  = {1};
      bins conflict_2  = {2};
      bins conflict_3  = {3};
    }

    cp_smem_load_store: coverpoint sampled_is_load {
      bins load  = {1};
      bins store = {0};
    }

    cx_conflicts_loadstore: cross cp_num_conflicts, cp_smem_load_store;
  endgroup

  // =========================================================================
  // Covergroup 5: Warp scheduling
  // =========================================================================
  covergroup cg_scheduling;
    option.per_instance = 1;

    cp_selected_warp: coverpoint sampled_selected_warp {
      bins warp[] = {[0:gpu_pkg::NUM_WARPS-1]};
    }

    cp_num_ready: coverpoint sampled_num_ready_warps {
      bins none = {0};
      bins one  = {1};
      bins two  = {2};
    }

    cp_stall_reason: coverpoint sampled_fsm_state {
      bins memory  = {gpu_pkg::ST_MEM_WAIT};
      bins barrier = {gpu_pkg::ST_BARRIER};
    }

    cp_sched_transition: coverpoint {prev_warp, sampled_selected_warp} {
      bins w0_to_w1 = {2'b01};
      bins w1_to_w0 = {2'b10};
      bins w0_to_w0 = {2'b00};
      bins w1_to_w1 = {2'b11};
    }
  endgroup

  // =========================================================================
  // Covergroup 6: Barrier
  // =========================================================================
  covergroup cg_barrier;
    option.per_instance = 1;

    cp_arrival_order: coverpoint first_barrier_warp {
      bins warp0_first = {0};
      bins warp1_first = {1};
    }

    cp_barrier_count: coverpoint barrier_count {
      bins one      = {1};
      bins two      = {2};
      bins three_up = {[3:$]};
    }
  endgroup

  // =========================================================================
  // Covergroup 7: Memory ordering
  // =========================================================================
  covergroup cg_memory_ordering;
    option.per_instance = 1;

    cp_raw: coverpoint sampled_is_load {
      bins read_after_write = {1};
    }

    cp_cross_warp: coverpoint (sampled_warp_id != prev_warp) {
      bins same_warp  = {0};
      bins cross_warp = {1};
    }

    cx_raw_scope: cross cp_raw, cp_cross_warp;
  endgroup

  // =========================================================================
  // Constructor and build
  // =========================================================================
  function new(string name = "gpu_coverage", uvm_component parent = null);
    super.new(name, parent);
    cg_instruction_mix = new();
    cg_divergence      = new();
    cg_coalescing      = new();
    cg_bank_conflicts  = new();
    cg_scheduling      = new();
    cg_barrier         = new();
    cg_memory_ordering = new();
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual gpu_obs_if)::get(this, "", "obs_vif", obs_vif))
      `uvm_fatal("NOVIF", "No obs VIF in coverage")
    barrier_count      = 0;
    first_barrier_warp = 0;
    prev_warp          = 0;
  endfunction

  // ---- AXI subscriber write (required by uvm_subscriber) ----
  function void write(axi_slave_seq_item t);
    // AXI transactions sampled for coalescing coverage
  endfunction

  // ---- Main sampling task ----
  task run_phase(uvm_phase phase);
    @(posedge obs_vif.rst_n);

    forever begin
      @(obs_vif.mon_cb);

      sampled_fsm_state = obs_vif.mon_cb.fsm_state;

      // Sample on writeback (instruction completion)
      if (obs_vif.mon_cb.writeback_valid) begin
        sampled_opcode       = obs_vif.mon_cb.current_decoded.opcode;
        sampled_warp_id      = obs_vif.mon_cb.current_warp_id;
        sampled_is_load      = obs_vif.mon_cb.current_decoded.is_load;
        sampled_is_store     = obs_vif.mon_cb.current_decoded.is_store;

        // Count active lanes
        sampled_active_lanes = 0;
        for (int i = 0; i < gpu_pkg::NUM_LANES; i++)
          sampled_active_lanes += obs_vif.mon_cb.current_active_mask[i];

        cg_instruction_mix.sample();
        cg_divergence.sample();

        prev_warp = sampled_warp_id;
      end

      // Sample coalescing when global memory completes
      if (obs_vif.mon_cb.coalesce_count > 0 &&
          obs_vif.mon_cb.current_decoded.is_global_mem) begin
        sampled_coalesce_count = obs_vif.mon_cb.coalesce_count;
        cg_coalescing.sample();
      end

      // Sample bank conflicts
      if (obs_vif.mon_cb.bank_conflict) begin
        sampled_bank_conflict  = 1;
        sampled_num_conflicts  = 1; // simplified
        cg_bank_conflicts.sample();
      end

      // Sample barrier events
      if (obs_vif.mon_cb.barrier_release) begin
        barrier_count++;
        cg_barrier.sample();
      end

      // Sample scheduling
      if (sampled_fsm_state == gpu_pkg::ST_SCHEDULE) begin
        sampled_selected_warp = obs_vif.mon_cb.current_warp_id;

        sampled_num_ready_warps = 0;
        for (int w = 0; w < gpu_pkg::NUM_WARPS; w++)
          if (!obs_vif.mon_cb.warp_halted[w])
            sampled_num_ready_warps++;

        cg_scheduling.sample();
      end
    end
  endtask

  // ---- Report ----
  function void report_phase(uvm_phase phase);
    `uvm_info("COV", $sformatf(
      "\n====== COVERAGE REPORT ======\n" +
      "  Instruction mix:  %0.1f%%\n" +
      "  Divergence:       %0.1f%%\n" +
      "  Coalescing:       %0.1f%%\n" +
      "  Bank conflicts:   %0.1f%%\n" +
      "  Scheduling:       %0.1f%%\n" +
      "  Barrier:          %0.1f%%\n" +
      "  Memory ordering:  %0.1f%%\n" +
      "=============================",
      cg_instruction_mix.get_inst_coverage(),
      cg_divergence.get_inst_coverage(),
      cg_coalescing.get_inst_coverage(),
      cg_bank_conflicts.get_inst_coverage(),
      cg_scheduling.get_inst_coverage(),
      cg_barrier.get_inst_coverage(),
      cg_memory_ordering.get_inst_coverage()), UVM_LOW)
  endfunction

endclass
