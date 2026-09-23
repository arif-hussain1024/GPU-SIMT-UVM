//=============================================================================
// gpu_core.sv — Top-level GPU SIMT core with master FSM
//=============================================================================
module gpu_core
  import gpu_pkg::*;
(
  input  logic                          clk,
  input  logic                          rst_n,

  // Instruction memory write port (for testbench program loading)
  input  logic                          imem_wen,
  input  logic [IMEM_ADDR_WIDTH-1:0]    imem_waddr,
  input  logic [DATA_WIDTH-1:0]         imem_wdata,

  // AXI4 Master interface (global memory)
  output logic [AXI_ADDR_WIDTH-1:0]     m_axi_awaddr,
  output logic [7:0]                    m_axi_awlen,
  output logic [2:0]                    m_axi_awsize,
  output logic [1:0]                    m_axi_awburst,
  output logic                          m_axi_awvalid,
  input  logic                          m_axi_awready,
  output logic [AXI_DATA_WIDTH-1:0]     m_axi_wdata,
  output logic [(AXI_DATA_WIDTH/8)-1:0] m_axi_wstrb,
  output logic                          m_axi_wlast,
  output logic                          m_axi_wvalid,
  input  logic                          m_axi_wready,
  input  logic [1:0]                    m_axi_bresp,
  input  logic                          m_axi_bvalid,
  output logic                          m_axi_bready,
  output logic [AXI_ADDR_WIDTH-1:0]     m_axi_araddr,
  output logic [7:0]                    m_axi_arlen,
  output logic [2:0]                    m_axi_arsize,
  output logic [1:0]                    m_axi_arburst,
  output logic                          m_axi_arvalid,
  input  logic                          m_axi_arready,
  input  logic [AXI_DATA_WIDTH-1:0]     m_axi_rdata,
  input  logic [1:0]                    m_axi_rresp,
  input  logic                          m_axi_rlast,
  input  logic                          m_axi_rvalid,
  output logic                          m_axi_rready,

  // Status / observation
  output logic                          core_halted,
  output fsm_state_t                    fsm_state,
  output logic [WARP_ID_WIDTH-1:0]      current_warp_id,
  output logic [NUM_LANES-1:0]          current_active_mask,
  output logic [IMEM_ADDR_WIDTH-1:0]    current_pc,
  output decoded_instr_t                current_decoded,
  output logic [2:0]                    obs_coalesce_count,
  output logic                          obs_bank_conflict,
  output logic                          obs_barrier_release,
  output logic [NUM_WARPS-1:0]          obs_warp_halted,
  output logic                          obs_writeback_valid,
  output logic [DATA_WIDTH-1:0]         obs_writeback_data [NUM_LANES]
);

  // =========================================================================
  // Internal signals
  // =========================================================================

  // FSM
  fsm_state_t state, state_next;
  assign fsm_state = state;

  // Scheduler
  logic [WARP_ID_WIDTH-1:0]   sched_warp;
  logic                       sched_valid;
  logic                       sched_en;
  logic [NUM_WARPS-1:0]       warp_ready;
  logic                       all_halted;

  // Active warp context
  logic [WARP_ID_WIDTH-1:0]   act_warp;
  logic [NUM_LANES-1:0]       act_mask;
  logic [IMEM_ADDR_WIDTH-1:0] act_pc;
  decoded_instr_t             act_decoded;

  assign current_warp_id    = act_warp;
  assign current_active_mask = act_mask;
  assign current_pc          = act_pc;
  assign current_decoded     = act_decoded;

  // Per-warp state signals
  logic [IMEM_ADDR_WIDTH-1:0] warp_pc          [NUM_WARPS];
  logic [NUM_LANES-1:0]       warp_mask        [NUM_WARPS];
  logic                       warp_barrier     [NUM_WARPS];
  logic                       warp_halted      [NUM_WARPS];
  logic                       warp_mem_stall   [NUM_WARPS];

  // Per-warp state control
  logic                       ws_pc_wen        [NUM_WARPS];
  logic [IMEM_ADDR_WIDTH-1:0] ws_pc_next       [NUM_WARPS];
  logic                       ws_mask_wen      [NUM_WARPS];
  logic [NUM_LANES-1:0]       ws_mask_next     [NUM_WARPS];
  logic                       ws_set_barrier   [NUM_WARPS];
  logic                       ws_clr_barrier   [NUM_WARPS];
  logic                       ws_set_halted    [NUM_WARPS];
  logic                       ws_set_mem_stall [NUM_WARPS];
  logic                       ws_clr_mem_stall [NUM_WARPS];

  // Instruction memory
  logic [DATA_WIDTH-1:0]      fetched_instr;

  // Decoder
  decoded_instr_t             decoded;

  // Register file
  logic [DATA_WIDTH-1:0]      rf_rs1_data [NUM_LANES];
  logic [DATA_WIDTH-1:0]      rf_rs2_data [NUM_LANES];
  logic                       rf_wen;
  logic [REG_ADDR_WIDTH-1:0]  rf_wr_addr;
  logic [DATA_WIDTH-1:0]      rf_wr_data  [NUM_LANES];
  logic [NUM_LANES-1:0]       rf_wr_mask;

  // ALU
  logic [DATA_WIDTH-1:0]      alu_result  [NUM_LANES];
  logic                       alu_cmp     [NUM_LANES];
  logic [DATA_WIDTH-1:0]      alu_op_b    [NUM_LANES];

  // Divergence stacks
  logic                       div_push        [NUM_WARPS];
  logic                       div_pop         [NUM_WARPS];
  logic [IMEM_ADDR_WIDTH-1:0] div_push_rpc    [NUM_WARPS];
  logic [NUM_LANES-1:0]       div_push_mask   [NUM_WARPS];
  logic [IMEM_ADDR_WIDTH-1:0] div_top_rpc     [NUM_WARPS];
  logic [NUM_LANES-1:0]       div_top_mask    [NUM_WARPS];
  logic                       div_empty       [NUM_WARPS];
  logic [$clog2(DIV_STACK_DEPTH):0] div_depth [NUM_WARPS];

  // Shared memory
  logic                       smem_req_valid;
  logic                       smem_req_wen;
  logic [DATA_WIDTH-1:0]      smem_req_addr   [NUM_LANES];
  logic [DATA_WIDTH-1:0]      smem_req_wdata  [NUM_LANES];
  logic [NUM_LANES-1:0]       smem_req_mask;
  logic [DATA_WIDTH-1:0]      smem_resp_rdata [NUM_LANES];
  logic                       smem_resp_done;
  logic                       smem_bank_conflict;
  logic [1:0]                 smem_num_conflicts;

  // Memory coalescer
  logic                       coal_req_valid;
  logic                       coal_req_wen;
  logic [AXI_ADDR_WIDTH-1:0]  coal_lane_addr  [NUM_LANES];
  logic [DATA_WIDTH-1:0]      coal_lane_wdata [NUM_LANES];
  logic [NUM_LANES-1:0]       coal_lane_mask;
  logic [DATA_WIDTH-1:0]      coal_lane_rdata [NUM_LANES];
  logic                       coal_done;
  logic [2:0]                 coal_count;
  logic                       coal_fully;

  // AXI <-> Coalescer bridge
  logic                       axi_int_req_valid;
  logic                       axi_int_req_wen;
  logic [AXI_ADDR_WIDTH-1:0]  axi_int_req_addr;
  logic [AXI_DATA_WIDTH-1:0]  axi_int_req_wdata;
  logic [AXI_DATA_WIDTH-1:0]  axi_int_resp_rdata;
  logic                       axi_int_resp_valid;
  logic                       axi_int_resp_ready;

  // Global memory latency hiding: per-warp writeback buffers
  logic                       gmem_wb_pending  [NUM_WARPS];
  logic [DATA_WIDTH-1:0]      gmem_wb_data     [NUM_WARPS][NUM_LANES];
  logic [REG_ADDR_WIDTH-1:0]  gmem_wb_rd       [NUM_WARPS];
  logic [NUM_LANES-1:0]       gmem_wb_mask     [NUM_WARPS];
  logic [WARP_ID_WIDTH-1:0]   gmem_owner_warp;
  logic                       gmem_pending;

  // Branch / divergence working signals
  logic [NUM_LANES-1:0]       taken_mask;
  logic [NUM_LANES-1:0]       not_taken_mask;
  logic                       is_divergent;

  // Barrier
  logic                       barrier_release;
  assign obs_barrier_release = barrier_release;
  assign obs_coalesce_count  = coal_count;
  assign obs_bank_conflict   = smem_bank_conflict;

  // Lane memory addresses
  logic [DATA_WIDTH-1:0]      lane_mem_addr [NUM_LANES];

  // =========================================================================
  // Module Instantiations
  // =========================================================================

  // ---- Instruction Memory ----
  instruction_memory u_imem (
    .clk   (clk),
    .rst_n (rst_n),
    .wen   (imem_wen),
    .waddr (imem_waddr),
    .wdata (imem_wdata),
    .raddr (warp_pc[act_warp]),
    .rdata (fetched_instr)
  );

  // ---- Instruction Decoder ----
  instruction_decoder u_decoder (
    .instr   (fetched_instr),
    .decoded (decoded)
  );

  // ---- Register File ----
  register_file u_regfile (
    .clk         (clk),
    .rst_n       (rst_n),
    .rd_warp_id  (act_warp),
    .rd_rs1_addr (act_decoded.rs1),
    .rd_rs2_addr (act_decoded.rs2),
    .rs1_data    (rf_rs1_data),
    .rs2_data    (rf_rs2_data),
    .wr_en       (rf_wen),
    .wr_warp_id  (act_warp),
    .wr_rd_addr  (rf_wr_addr),
    .wr_data     (rf_wr_data),
    .wr_mask     (rf_wr_mask)
  );

  // ---- Warp Scheduler ----
  warp_scheduler u_sched (
    .clk           (clk),
    .rst_n         (rst_n),
    .warp_ready    (warp_ready),
    .schedule_en   (sched_en),
    .selected_warp (sched_warp),
    .warp_valid    (sched_valid),
    .all_halted    (all_halted)
  );

  // ---- Warp State (per warp) ----
  genvar gw;
  generate
    for (gw = 0; gw < NUM_WARPS; gw++) begin : gen_warp_state
      warp_state u_wstate (
        .clk             (clk),
        .rst_n           (rst_n),
        .pc_wen          (ws_pc_wen[gw]),
        .pc_next         (ws_pc_next[gw]),
        .pc              (warp_pc[gw]),
        .mask_wen        (ws_mask_wen[gw]),
        .mask_next       (ws_mask_next[gw]),
        .active_mask     (warp_mask[gw]),
        .set_barrier     (ws_set_barrier[gw]),
        .clr_barrier     (ws_clr_barrier[gw]),
        .set_halted      (ws_set_halted[gw]),
        .set_mem_stall   (ws_set_mem_stall[gw]),
        .clr_mem_stall   (ws_clr_mem_stall[gw]),
        .barrier_pending (warp_barrier[gw]),
        .halted          (warp_halted[gw]),
        .mem_stall       (warp_mem_stall[gw]),
        .ready           ()  // computed separately with gmem_wb_pending
      );
    end
  endgenerate

  // Ready = base ready AND (not waiting for gmem writeback that hasn't arrived)
  always_comb begin
    for (int w = 0; w < NUM_WARPS; w++) begin
      warp_ready[w] = !warp_mem_stall[w] && !warp_barrier[w] && !warp_halted[w];
      // If warp has pending writeback, it IS ready (needs to do writeback)
      if (gmem_wb_pending[w])
        warp_ready[w] = 1'b1;
    end
    obs_warp_halted = {warp_halted[1], warp_halted[0]};
  end

  // ---- Divergence Stacks (per warp) ----
  generate
    for (gw = 0; gw < NUM_WARPS; gw++) begin : gen_div_stack
      divergence_stack u_divstack (
        .clk                (clk),
        .rst_n              (rst_n),
        .push               (div_push[gw]),
        .push_reconverge_pc (div_push_rpc[gw]),
        .push_pending_mask  (div_push_mask[gw]),
        .pop                (div_pop[gw]),
        .top_reconverge_pc  (div_top_rpc[gw]),
        .top_pending_mask   (div_top_mask[gw]),
        .empty              (div_empty[gw]),
        .full               (),
        .depth              (div_depth[gw])
      );
    end
  endgenerate

  // ---- ALU Lanes ----
  genvar gl;
  generate
    for (gl = 0; gl < NUM_LANES; gl++) begin : gen_alu
      alu u_alu (
        .operand_a  (rf_rs1_data[gl]),
        .operand_b  (alu_op_b[gl]),
        .opcode     (act_decoded.opcode),
        .result     (alu_result[gl]),
        .cmp_result (alu_cmp[gl])
      );
    end
  endgenerate

  // ALU operand B selection: rs2 for R-type, sign-extended immediate for I-type
  always_comb begin
    for (int l = 0; l < NUM_LANES; l++) begin
      if (act_decoded.itype == ITYPE_R || act_decoded.itype == ITYPE_B)
        alu_op_b[l] = rf_rs2_data[l];
      else
        alu_op_b[l] = {{(DATA_WIDTH-22){act_decoded.immediate[21]}}, act_decoded.immediate};
    end
  end

  // ---- Shared Memory ----
  shared_memory u_smem (
    .clk            (clk),
    .rst_n          (rst_n),
    .req_valid      (smem_req_valid),
    .req_wen        (smem_req_wen),
    .req_addr       (smem_req_addr),
    .req_wdata      (smem_req_wdata),
    .req_mask       (smem_req_mask),
    .resp_rdata     (smem_resp_rdata),
    .resp_done      (smem_resp_done),
    .bank_conflict  (smem_bank_conflict),
    .num_conflicts  (smem_num_conflicts)
  );

  // ---- Memory Coalescer ----
  memory_coalescer u_coalescer (
    .clk             (clk),
    .rst_n           (rst_n),
    .req_valid       (coal_req_valid),
    .req_wen         (coal_req_wen),
    .lane_addr       (coal_lane_addr),
    .lane_wdata      (coal_lane_wdata),
    .lane_mask       (coal_lane_mask),
    .lane_rdata      (coal_lane_rdata),
    .coalesce_done   (coal_done),
    .coalesce_count  (coal_count),
    .fully_coalesced (coal_fully),
    .axi_req_valid   (axi_int_req_valid),
    .axi_req_wen     (axi_int_req_wen),
    .axi_req_addr    (axi_int_req_addr),
    .axi_req_wdata   (axi_int_req_wdata),
    .axi_resp_rdata  (axi_int_resp_rdata),
    .axi_resp_valid  (axi_int_resp_valid),
    .axi_resp_ready  (axi_int_resp_ready)
  );

  // ---- AXI Master ----
  axi_master_if u_axi (
    .clk            (clk),
    .rst_n          (rst_n),
    .req_valid      (axi_int_req_valid),
    .req_wen        (axi_int_req_wen),
    .req_addr       (axi_int_req_addr),
    .req_wdata      (axi_int_req_wdata),
    .resp_rdata     (axi_int_resp_rdata),
    .resp_valid     (axi_int_resp_valid),
    .resp_ready     (axi_int_resp_ready),
    .m_axi_awaddr   (m_axi_awaddr),
    .m_axi_awlen    (m_axi_awlen),
    .m_axi_awsize   (m_axi_awsize),
    .m_axi_awburst  (m_axi_awburst),
    .m_axi_awvalid  (m_axi_awvalid),
    .m_axi_awready  (m_axi_awready),
    .m_axi_wdata    (m_axi_wdata),
    .m_axi_wstrb    (m_axi_wstrb),
    .m_axi_wlast    (m_axi_wlast),
    .m_axi_wvalid   (m_axi_wvalid),
    .m_axi_wready   (m_axi_wready),
    .m_axi_bresp    (m_axi_bresp),
    .m_axi_bvalid   (m_axi_bvalid),
    .m_axi_bready   (m_axi_bready),
    .m_axi_araddr   (m_axi_araddr),
    .m_axi_arlen    (m_axi_arlen),
    .m_axi_arsize   (m_axi_arsize),
    .m_axi_arburst  (m_axi_arburst),
    .m_axi_arvalid  (m_axi_arvalid),
    .m_axi_arready  (m_axi_arready),
    .m_axi_rdata    (m_axi_rdata),
    .m_axi_rresp    (m_axi_rresp),
    .m_axi_rlast    (m_axi_rlast),
    .m_axi_rvalid   (m_axi_rvalid),
    .m_axi_rready   (m_axi_rready)
  );

  // =========================================================================
  // Lane memory address computation
  // =========================================================================
  always_comb begin
    for (int l = 0; l < NUM_LANES; l++) begin
      // For loads: addr = rs1 + imm; for stores: addr = rs_base(rs2) + imm
      if (act_decoded.is_store)
        lane_mem_addr[l] = rf_rs2_data[l] +
          {{(DATA_WIDTH-22){act_decoded.immediate[21]}}, act_decoded.immediate};
      else
        lane_mem_addr[l] = rf_rs1_data[l] +
          {{(DATA_WIDTH-22){act_decoded.immediate[21]}}, act_decoded.immediate};
    end
  end

  // =========================================================================
  // Branch divergence detection
  // =========================================================================
  always_comb begin
    taken_mask     = '0;
    not_taken_mask = '0;
    is_divergent   = 1'b0;

    if (act_decoded.is_branch) begin
      for (int l = 0; l < NUM_LANES; l++) begin
        if (act_mask[l])
          taken_mask[l] = alu_cmp[l];
      end
      not_taken_mask = act_mask & ~taken_mask;
      is_divergent   = (taken_mask != '0) && (not_taken_mask != '0);
    end
  end

  // =========================================================================
  // Barrier release detection
  // =========================================================================
  always_comb begin
    barrier_release = 1'b1;
    for (int w = 0; w < NUM_WARPS; w++) begin
      if (!warp_barrier[w] && !warp_halted[w])
        barrier_release = 1'b0;
    end
    // At least one warp must be at barrier
    if (!warp_barrier[0] && !warp_barrier[1])
      barrier_release = 1'b0;
  end

  // =========================================================================
  // Global memory completion: async writeback buffer fill
  // =========================================================================
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      gmem_pending <= 1'b0;
      for (int w = 0; w < NUM_WARPS; w++) begin
        gmem_wb_pending[w] <= 1'b0;
        gmem_wb_rd[w]      <= '0;
        gmem_wb_mask[w]    <= '0;
        for (int l = 0; l < NUM_LANES; l++)
          gmem_wb_data[w][l] <= '0;
      end
      gmem_owner_warp <= '0;
    end else begin
      // When coalescer finishes, buffer results for the owning warp
      if (coal_done && gmem_pending) begin
        gmem_pending <= 1'b0;
        for (int l = 0; l < NUM_LANES; l++)
          gmem_wb_data[gmem_owner_warp][l] <= coal_lane_rdata[l];
        // For loads, mark writeback pending
        if (!coal_req_wen)
          gmem_wb_pending[gmem_owner_warp] <= 1'b1;
        // Clear mem_stall handled in FSM control below
      end

      // Clear writeback pending after FSM consumes it
      if (state == ST_WRITEBACK && gmem_wb_pending[act_warp])
        gmem_wb_pending[act_warp] <= 1'b0;

      // Set pending when FSM issues gmem request
      if (state == ST_MEM_REQ && act_decoded.is_global_mem) begin
        gmem_pending    <= 1'b1;
        gmem_owner_warp <= act_warp;
        gmem_wb_rd[act_warp]   <= act_decoded.rd;
        gmem_wb_mask[act_warp] <= act_mask;
      end
    end
  end

  // =========================================================================
  // Master FSM
  // =========================================================================
  assign core_halted = all_halted;

  // Default all warp-state controls to inactive
  always_comb begin
    for (int w = 0; w < NUM_WARPS; w++) begin
      ws_pc_wen[w]        = 1'b0;
      ws_pc_next[w]       = '0;
      ws_mask_wen[w]      = 1'b0;
      ws_mask_next[w]     = '0;
      ws_set_barrier[w]   = 1'b0;
      ws_clr_barrier[w]   = 1'b0;
      ws_set_halted[w]    = 1'b0;
      ws_set_mem_stall[w] = 1'b0;
      ws_clr_mem_stall[w] = 1'b0;
      div_push[w]         = 1'b0;
      div_push_rpc[w]     = '0;
      div_push_mask[w]    = '0;
      div_pop[w]          = 1'b0;
    end

    sched_en       = 1'b0;
    rf_wen         = 1'b0;
    rf_wr_addr     = '0;
    rf_wr_mask     = '0;
    smem_req_valid = 1'b0;
    smem_req_wen   = 1'b0;
    coal_req_valid = 1'b0;
    coal_req_wen   = 1'b0;
    coal_lane_mask = '0;

    obs_writeback_valid = 1'b0;

    for (int l = 0; l < NUM_LANES; l++) begin
      rf_wr_data[l]      = '0;
      smem_req_addr[l]   = '0;
      smem_req_wdata[l]  = '0;
      coal_lane_addr[l]  = '0;
      coal_lane_wdata[l] = '0;
      obs_writeback_data[l] = '0;
    end
    smem_req_mask = '0;
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state       <= ST_IDLE;
      act_warp    <= '0;
      act_mask    <= '0;
      act_pc      <= '0;
      act_decoded <= '0;
    end else begin
      case (state)
        // ----------------------------------------------------------------
        ST_IDLE: begin
          state <= ST_SCHEDULE;
        end

        // ----------------------------------------------------------------
        ST_SCHEDULE: begin
          // Check if selected warp has pending gmem writeback
          if (sched_valid) begin
            act_warp <= sched_warp;
            act_mask <= warp_mask[sched_warp];
            act_pc   <= warp_pc[sched_warp];
            if (gmem_wb_pending[sched_warp]) begin
              // Go directly to writeback with buffered data
              act_decoded <= '0;
              act_decoded.is_load <= 1'b1;
              act_decoded.rd <= gmem_wb_rd[sched_warp];
              state <= ST_WRITEBACK;
            end else begin
              // Check reconvergence: if PC == top of divergence stack
              if (!div_empty[sched_warp] &&
                  warp_pc[sched_warp] == div_top_rpc[sched_warp]) begin
                // Reconverge: restore mask from stack
                state <= ST_DIVERGE;
              end else begin
                state <= ST_FETCH;
              end
            end
          end else if (all_halted) begin
            state <= ST_IDLE;
          end
          // else: no ready warp, stay in SCHEDULE (spin)
        end

        // ----------------------------------------------------------------
        ST_FETCH: begin
          // Instruction memory read is combinational; data available next cycle
          state <= ST_DECODE;
        end

        // ----------------------------------------------------------------
        ST_DECODE: begin
          act_decoded <= decoded;
          state       <= ST_EXECUTE;
        end

        // ----------------------------------------------------------------
        ST_EXECUTE: begin
          if (act_decoded.is_halt) begin
            // Halt this warp
            state <= ST_SCHEDULE;
          end else if (act_decoded.is_barrier) begin
            state <= ST_BARRIER;
          end else if (act_decoded.is_branch) begin
            state <= ST_DIVERGE;
          end else if (act_decoded.is_memory) begin
            state <= ST_MEM_REQ;
          end else begin
            // ALU, TID, NOP — go to writeback
            state <= ST_WRITEBACK;
          end
        end

        // ----------------------------------------------------------------
        ST_MEM_REQ: begin
          if (act_decoded.is_shared_mem) begin
            // Shared memory: wait for completion
            state <= ST_MEM_WAIT;
          end else if (act_decoded.is_global_mem) begin
            // Global memory: start coalescer, then return to scheduler
            // (latency hiding — other warps can execute while this one waits)
            state <= ST_MEM_WAIT;
          end
        end

        // ----------------------------------------------------------------
        ST_MEM_WAIT: begin
          if (act_decoded.is_shared_mem && smem_resp_done) begin
            state <= ST_WRITEBACK;
          end else if (act_decoded.is_global_mem && coal_done) begin
            if (act_decoded.is_load)
              state <= ST_WRITEBACK;
            else begin
              // Store complete, advance PC and schedule next
              state <= ST_SCHEDULE;
            end
          end
        end

        // ----------------------------------------------------------------
        ST_WRITEBACK: begin
          state <= ST_SCHEDULE;
        end

        // ----------------------------------------------------------------
        ST_DIVERGE: begin
          // Divergence / reconvergence handling
          state <= ST_SCHEDULE;
        end

        // ----------------------------------------------------------------
        ST_BARRIER: begin
          state <= ST_SCHEDULE;
        end

        default: state <= ST_IDLE;
      endcase
    end
  end

  // =========================================================================
  // FSM output logic (active in each state)
  // =========================================================================
  always_comb begin
    // Schedule
    if (state == ST_SCHEDULE)
      sched_en = 1'b1;

    // EXECUTE: set halt flag
    if (state == ST_EXECUTE && act_decoded.is_halt) begin
      ws_set_halted[act_warp] = 1'b1;
      // Advance PC past HALT
      ws_pc_wen[act_warp]  = 1'b1;
      ws_pc_next[act_warp] = act_pc + 1;
    end

    // MEM_REQ: initiate memory access
    if (state == ST_MEM_REQ) begin
      if (act_decoded.is_shared_mem) begin
        smem_req_valid = 1'b1;
        smem_req_wen   = act_decoded.is_store;
        smem_req_mask  = act_mask;
        for (int l = 0; l < NUM_LANES; l++) begin
          smem_req_addr[l]  = lane_mem_addr[l];
          smem_req_wdata[l] = rf_rs1_data[l]; // rs_data for stores
        end
      end else if (act_decoded.is_global_mem) begin
        coal_req_valid = 1'b1;
        coal_req_wen   = act_decoded.is_store;
        coal_lane_mask = act_mask;
        for (int l = 0; l < NUM_LANES; l++) begin
          coal_lane_addr[l]  = lane_mem_addr[l];
          coal_lane_wdata[l] = rf_rs1_data[l]; // rs_data for stores
        end
      end
    end

    // WRITEBACK: write results to register file
    if (state == ST_WRITEBACK) begin
      obs_writeback_valid = 1'b1;

      if (gmem_wb_pending[act_warp]) begin
        // Global memory load writeback (from buffer)
        rf_wen     = 1'b1;
        rf_wr_addr = gmem_wb_rd[act_warp];
        rf_wr_mask = gmem_wb_mask[act_warp];
        for (int l = 0; l < NUM_LANES; l++) begin
          rf_wr_data[l] = gmem_wb_data[act_warp][l];
          obs_writeback_data[l] = gmem_wb_data[act_warp][l];
        end
        // Clear mem stall
        ws_clr_mem_stall[act_warp] = 1'b1;
      end else if (act_decoded.is_load && act_decoded.is_shared_mem) begin
        // Shared memory load writeback
        rf_wen     = 1'b1;
        rf_wr_addr = act_decoded.rd;
        rf_wr_mask = act_mask;
        for (int l = 0; l < NUM_LANES; l++) begin
          rf_wr_data[l] = smem_resp_rdata[l];
          obs_writeback_data[l] = smem_resp_rdata[l];
        end
      end else if (act_decoded.is_load && act_decoded.is_global_mem) begin
        // Inline global load writeback (no latency hiding path)
        rf_wen     = 1'b1;
        rf_wr_addr = act_decoded.rd;
        rf_wr_mask = act_mask;
        for (int l = 0; l < NUM_LANES; l++) begin
          rf_wr_data[l] = coal_lane_rdata[l];
          obs_writeback_data[l] = coal_lane_rdata[l];
        end
      end else if (act_decoded.is_tid) begin
        // TID: Rd = warp_id * NUM_LANES + lane_id
        rf_wen     = 1'b1;
        rf_wr_addr = act_decoded.rd;
        rf_wr_mask = act_mask;
        for (int l = 0; l < NUM_LANES; l++) begin
          rf_wr_data[l] = act_warp * NUM_LANES + l;
          obs_writeback_data[l] = act_warp * NUM_LANES + l;
        end
      end else if (act_decoded.is_alu) begin
        // ALU result writeback
        rf_wen     = 1'b1;
        rf_wr_addr = act_decoded.rd;
        rf_wr_mask = act_mask;
        for (int l = 0; l < NUM_LANES; l++) begin
          rf_wr_data[l] = alu_result[l];
          obs_writeback_data[l] = alu_result[l];
        end
      end

      // Advance PC (unless gmem writeback, which already advanced in MEM_REQ)
      if (!gmem_wb_pending[act_warp]) begin
        ws_pc_wen[act_warp]  = 1'b1;
        ws_pc_next[act_warp] = act_pc + 1;
      end
    end

    // DIVERGE: handle branch divergence and reconvergence
    if (state == ST_DIVERGE) begin
      if (act_decoded.is_branch) begin
        // Branch execution
        if (is_divergent) begin
          // Divergent: push stack, mask to not-taken, PC+1
          div_push[act_warp]      = 1'b1;
          div_push_rpc[act_warp]  = act_pc + {{(IMEM_ADDR_WIDTH-22){act_decoded.immediate[21]}},
                                               act_decoded.immediate[IMEM_ADDR_WIDTH-1:0]};
          div_push_mask[act_warp] = taken_mask;

          ws_mask_wen[act_warp]   = 1'b1;
          ws_mask_next[act_warp]  = not_taken_mask;
          ws_pc_wen[act_warp]     = 1'b1;
          ws_pc_next[act_warp]    = act_pc + 1;  // execute not-taken path first
        end else if (taken_mask != '0) begin
          // All active lanes taken
          ws_pc_wen[act_warp]     = 1'b1;
          ws_pc_next[act_warp]    = act_pc + {{(IMEM_ADDR_WIDTH-22){act_decoded.immediate[21]}},
                                               act_decoded.immediate[IMEM_ADDR_WIDTH-1:0]};
        end else begin
          // No lanes taken — fall through
          ws_pc_wen[act_warp]     = 1'b1;
          ws_pc_next[act_warp]    = act_pc + 1;
        end
      end else begin
        // Reconvergence: PC matches top of divergence stack
        div_pop[act_warp]       = 1'b1;
        ws_mask_wen[act_warp]   = 1'b1;
        ws_mask_next[act_warp]  = div_top_mask[act_warp] | warp_mask[act_warp];
        // PC stays (execute current instruction with restored mask)
      end
    end

    // MEM_WAIT → SCHEDULE for global stores (advance PC)
    if (state == ST_MEM_WAIT && act_decoded.is_global_mem &&
        act_decoded.is_store && coal_done) begin
      ws_pc_wen[act_warp]  = 1'b1;
      ws_pc_next[act_warp] = act_pc + 1;
    end

    // MEM_WAIT → SCHEDULE for shared stores
    if (state == ST_MEM_WAIT && act_decoded.is_shared_mem &&
        act_decoded.is_store && smem_resp_done) begin
      ws_pc_wen[act_warp]  = 1'b1;
      ws_pc_next[act_warp] = act_pc + 1;
    end

    // BARRIER: set barrier flag for this warp, check for release
    if (state == ST_BARRIER) begin
      ws_set_barrier[act_warp] = 1'b1;
      ws_pc_wen[act_warp]      = 1'b1;
      ws_pc_next[act_warp]     = act_pc + 1;
      // If all warps at barrier, release all
      if (barrier_release) begin
        for (int w = 0; w < NUM_WARPS; w++)
          ws_clr_barrier[w] = 1'b1;
      end
    end
  end

endmodule
