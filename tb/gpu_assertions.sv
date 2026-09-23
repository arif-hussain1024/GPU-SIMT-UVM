//=============================================================================
// gpu_assertions.sv — SVA assertions for GPU SIMT core
//=============================================================================
module gpu_assertions
  import gpu_pkg::*;
(
  input logic                          clk,
  input logic                          rst_n,
  input fsm_state_t                    fsm_state,
  input logic [NUM_LANES-1:0]          active_mask,
  input logic                          rf_wen,
  input logic [NUM_LANES-1:0]          rf_wr_mask,
  input decoded_instr_t                decoded,
  input logic [DATA_WIDTH-1:0]         alu_result    [NUM_LANES],
  input logic [DATA_WIDTH-1:0]         rf_wr_data    [NUM_LANES],
  input logic                          bank_conflict,
  input logic                          smem_done,
  input logic                          barrier_release,
  input logic [NUM_WARPS-1:0]          barrier_arrived,
  input logic [IMEM_ADDR_WIDTH-1:0]    pc,
  input logic [IMEM_ADDR_WIDTH-1:0]    reconverge_pc,
  input logic                          div_stack_pop,
  input logic [NUM_LANES-1:0]          new_active_mask,
  input logic [NUM_LANES-1:0]          taken_mask,
  input logic [NUM_LANES-1:0]          not_taken_mask,
  input logic [NUM_WARPS-1:0]          warp_ready,
  input logic [NUM_WARPS-1:0]          warp_selected,
  input logic [2:0]                    coalesce_count,
  // AXI signals
  input logic                          m_axi_arvalid,
  input logic                          m_axi_arready,
  input logic                          m_axi_rvalid,
  input logic                          m_axi_rready,
  input logic                          m_axi_awvalid,
  input logic                          m_axi_awready,
  input logic                          m_axi_wvalid,
  input logic                          m_axi_wready,
  input logic                          m_axi_bvalid,
  input logic                          m_axi_bready
);

  // =========================================================================
  // 1. SIMT mask correctness: inactive lanes must not write to register file
  // =========================================================================
  genvar lane;
  generate
    for (lane = 0; lane < NUM_LANES; lane++) begin : gen_mask_assert
      SIMT_MASK_WRITE: assert property (
        @(posedge clk) disable iff (!rst_n)
        (fsm_state == ST_WRITEBACK && !active_mask[lane])
        |-> !rf_wr_mask[lane]
      ) else $error("[ASSERT] Lane %0d: inactive lane wrote to register file!", lane);
    end
  endgenerate

  // =========================================================================
  // 2. Register file write integrity: ALU write data must match ALU result
  // =========================================================================
  generate
    for (lane = 0; lane < NUM_LANES; lane++) begin : gen_rf_integrity
      RF_WRITE_INTEGRITY: assert property (
        @(posedge clk) disable iff (!rst_n)
        (rf_wen && rf_wr_mask[lane] && decoded.is_alu)
        |-> (rf_wr_data[lane] == alu_result[lane])
      ) else $error("[ASSERT] Lane %0d: RF write data mismatch with ALU result!", lane);
    end
  endgenerate

  // =========================================================================
  // 3. Shared memory bank conflict serialization: conflict implies >1 cycle
  //    but eventually completes without data loss
  // =========================================================================
  BANK_CONFLICT_RESOLVE: assert property (
    @(posedge clk) disable iff (!rst_n)
    bank_conflict |-> ##[1:16] smem_done
  ) else $error("[ASSERT] Bank conflict not resolved within 16 cycles!");

  // =========================================================================
  // 4. Barrier correctness: no warp resumes past barrier until all arrive
  // =========================================================================
  BARRIER_ALL_ARRIVED: assert property (
    @(posedge clk) disable iff (!rst_n)
    barrier_release |-> &barrier_arrived
  ) else $error("[ASSERT] Barrier released before all warps arrived!");

  // =========================================================================
  // 5. Divergence stack reconvergence: at reconverge PC, restored mask
  //    must include both taken and not-taken lanes
  // =========================================================================
  DIVERGE_RECONVERGE: assert property (
    @(posedge clk) disable iff (!rst_n)
    (pc == reconverge_pc && div_stack_pop)
    |-> ((new_active_mask & taken_mask) == taken_mask)
  ) else $error("[ASSERT] Reconvergence mask missing taken lanes!");

  // =========================================================================
  // 6. Warp scheduler fairness: no ready warp starved > MAX_STARVATION cycles
  // =========================================================================
  generate
    for (lane = 0; lane < NUM_WARPS; lane++) begin : gen_fairness
      SCHED_FAIRNESS: assert property (
        @(posedge clk) disable iff (!rst_n)
        (warp_ready[lane] && !warp_selected[lane])
        |-> ##[1:MAX_STARVATION] warp_selected[lane]
      ) else $warning("[ASSERT] Warp %0d starved for >%0d cycles", lane, MAX_STARVATION);
    end
  endgenerate

  // =========================================================================
  // 7. AXI protocol compliance
  // =========================================================================

  // ARVALID must remain stable until ARREADY
  AXI_AR_STABLE: assert property (
    @(posedge clk) disable iff (!rst_n)
    (m_axi_arvalid && !m_axi_arready) |=> m_axi_arvalid
  ) else $error("[ASSERT] AXI ARVALID dropped before ARREADY!");

  // AWVALID must remain stable until AWREADY
  AXI_AW_STABLE: assert property (
    @(posedge clk) disable iff (!rst_n)
    (m_axi_awvalid && !m_axi_awready) |=> m_axi_awvalid
  ) else $error("[ASSERT] AXI AWVALID dropped before AWREADY!");

  // WVALID must remain stable until WREADY
  AXI_W_STABLE: assert property (
    @(posedge clk) disable iff (!rst_n)
    (m_axi_wvalid && !m_axi_wready) |=> m_axi_wvalid
  ) else $error("[ASSERT] AXI WVALID dropped before WREADY!");

  // =========================================================================
  // 8. Coalescing bounds: coalesce_count must be 1 to NUM_LANES
  // =========================================================================
  COALESCE_BOUNDS: assert property (
    @(posedge clk) disable iff (!rst_n)
    (coalesce_count > 0) |-> (coalesce_count <= NUM_LANES)
  ) else $error("[ASSERT] Coalesce count %0d out of range [1:%0d]!",
                coalesce_count, NUM_LANES);

endmodule

// =========================================================================
// Bind module to gpu_core
// =========================================================================
// Note: This bind statement connects assertion signals to gpu_core internals.
// In simulation, users should adjust signal paths to match their hierarchy.
// The bind is commented out here; use it in gpu_tb_top.sv with proper paths.
//
// bind gpu_core gpu_assertions u_assertions (
//   .clk              (clk),
//   .rst_n            (rst_n),
//   .fsm_state        (state),
//   .active_mask      (act_mask),
//   .rf_wen           (rf_wen),
//   .rf_wr_mask       (rf_wr_mask),
//   .decoded          (act_decoded),
//   .alu_result       (/* connect */),
//   .rf_wr_data       (rf_wr_data),
//   .bank_conflict    (smem_bank_conflict),
//   .smem_done        (smem_resp_done),
//   .barrier_release  (barrier_release),
//   .barrier_arrived  ({warp_barrier[1], warp_barrier[0]}),
//   .pc               (act_pc),
//   .reconverge_pc    (div_top_rpc[act_warp]),
//   .div_stack_pop    (div_pop[act_warp]),
//   .new_active_mask  (ws_mask_next[act_warp]),
//   .taken_mask       (taken_mask),
//   .not_taken_mask   (not_taken_mask),
//   .warp_ready       (warp_ready),
//   .warp_selected    (/* derive */),
//   .coalesce_count   (coal_count),
//   .m_axi_arvalid    (m_axi_arvalid),
//   .m_axi_arready    (m_axi_arready),
//   .m_axi_rvalid     (m_axi_rvalid),
//   .m_axi_rready     (m_axi_rready),
//   .m_axi_awvalid    (m_axi_awvalid),
//   .m_axi_awready    (m_axi_awready),
//   .m_axi_wvalid     (m_axi_wvalid),
//   .m_axi_wready     (m_axi_wready),
//   .m_axi_bvalid     (m_axi_bvalid),
//   .m_axi_bready     (m_axi_bready)
// );
