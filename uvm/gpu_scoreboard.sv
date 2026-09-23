//=============================================================================
// gpu_scoreboard.sv — Behavioral golden reference model
//=============================================================================
class gpu_scoreboard extends uvm_scoreboard;
  `uvm_component_utils(gpu_scoreboard)

  // Virtual interface for observing DUT
  virtual gpu_obs_if obs_vif;

  // ---- Reference model state ----
  // Per-thread register files: [warp][lane][reg]
  logic [gpu_pkg::DATA_WIDTH-1:0] ref_regs [gpu_pkg::NUM_WARPS][gpu_pkg::NUM_LANES][gpu_pkg::NUM_REGS];

  // Shared memory model
  logic [gpu_pkg::DATA_WIDTH-1:0] ref_smem [gpu_pkg::SHARED_MEM_SIZE/4]; // word-addressed

  // Global memory model (associative array)
  logic [gpu_pkg::AXI_DATA_WIDTH-1:0] ref_gmem [logic [gpu_pkg::AXI_ADDR_WIDTH-1:0]];

  // Per-warp state
  logic [gpu_pkg::IMEM_ADDR_WIDTH-1:0] ref_pc        [gpu_pkg::NUM_WARPS];
  logic [gpu_pkg::NUM_LANES-1:0]       ref_mask      [gpu_pkg::NUM_WARPS];
  logic                                ref_halted    [gpu_pkg::NUM_WARPS];

  // Program storage (loaded for reference execution)
  logic [31:0]                         ref_program   [gpu_pkg::IMEM_DEPTH];
  int                                  program_size;

  // Statistics
  int unsigned                         total_checks;
  int unsigned                         total_errors;
  int unsigned                         total_instructions;

  // Analysis port connections
  uvm_analysis_imp #(axi_slave_seq_item, gpu_scoreboard) axi_rd_imp;
  uvm_analysis_imp_wr #(axi_slave_seq_item, gpu_scoreboard) axi_wr_imp;

  function new(string name = "gpu_scoreboard", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    axi_rd_imp = new("axi_rd_imp", this);
    axi_wr_imp = new("axi_wr_imp", this);
    if (!uvm_config_db#(virtual gpu_obs_if)::get(this, "", "obs_vif", obs_vif))
      `uvm_fatal("NOVIF", "No observation VIF in scoreboard")
  endfunction

  // ---- Initialize reference state ----
  function void reset_state();
    total_checks      = 0;
    total_errors      = 0;
    total_instructions = 0;
    program_size      = 0;

    for (int w = 0; w < gpu_pkg::NUM_WARPS; w++) begin
      ref_pc[w]     = '0;
      ref_mask[w]   = {gpu_pkg::NUM_LANES{1'b1}};
      ref_halted[w] = 1'b0;
      for (int l = 0; l < gpu_pkg::NUM_LANES; l++)
        for (int r = 0; r < gpu_pkg::NUM_REGS; r++)
          ref_regs[w][l][r] = '0;
    end

    for (int i = 0; i < gpu_pkg::SHARED_MEM_SIZE/4; i++)
      ref_smem[i] = '0;

    ref_gmem.delete();
  endfunction

  // ---- Load program into reference model ----
  function void load_program(logic [31:0] prog[], int size);
    program_size = size;
    for (int i = 0; i < size; i++)
      ref_program[i] = prog[i];
    for (int i = size; i < gpu_pkg::IMEM_DEPTH; i++)
      ref_program[i] = {gpu_pkg::OP_NOP, 28'b0};
  endfunction

  // ---- Pre-load global memory in reference ----
  function void preload_gmem(logic [gpu_pkg::AXI_ADDR_WIDTH-1:0] addr,
                             logic [gpu_pkg::AXI_DATA_WIDTH-1:0] data);
    ref_gmem[addr] = data;
  endfunction

  // ---- Execute one instruction for reference model ----
  function void ref_execute(int warp_id, gpu_pkg::decoded_instr_t dec,
                            logic [gpu_pkg::NUM_LANES-1:0] mask);
    logic [gpu_pkg::DATA_WIDTH-1:0] rs1_val, rs2_val, result;
    logic [gpu_pkg::DATA_WIDTH-1:0] addr;

    for (int lane = 0; lane < gpu_pkg::NUM_LANES; lane++) begin
      if (!mask[lane]) continue;

      rs1_val = ref_regs[warp_id][lane][dec.rs1];
      rs2_val = ref_regs[warp_id][lane][dec.rs2];

      case (dec.opcode)
        gpu_pkg::OP_ADD:  result = rs1_val + rs2_val;
        gpu_pkg::OP_SUB:  result = rs1_val - rs2_val;
        gpu_pkg::OP_MUL:  result = rs1_val * rs2_val;
        gpu_pkg::OP_AND:  result = rs1_val & rs2_val;
        gpu_pkg::OP_SLT:  result = ($signed(rs1_val) < $signed(rs2_val)) ? 32'd1 : 32'd0;
        gpu_pkg::OP_ADDI: begin
          result = rs1_val + {{(gpu_pkg::DATA_WIDTH-22){dec.immediate[21]}}, dec.immediate};
        end
        gpu_pkg::OP_TID: begin
          result = warp_id * gpu_pkg::NUM_LANES + lane;
        end
        gpu_pkg::OP_LDS: begin
          addr = rs1_val + {{(gpu_pkg::DATA_WIDTH-22){dec.immediate[21]}}, dec.immediate};
          result = ref_smem[addr[gpu_pkg::DATA_WIDTH-1:2]];
        end
        gpu_pkg::OP_STS: begin
          addr = rs2_val + {{(gpu_pkg::DATA_WIDTH-22){dec.immediate[21]}}, dec.immediate};
          ref_smem[addr[gpu_pkg::DATA_WIDTH-1:2]] = rs1_val;
          continue; // no rd write
        end
        gpu_pkg::OP_LDG: begin
          addr = rs1_val + {{(gpu_pkg::DATA_WIDTH-22){dec.immediate[21]}}, dec.immediate};
          result = ref_gmem.exists(addr) ? ref_gmem[addr] : '0;
        end
        gpu_pkg::OP_STG: begin
          addr = rs2_val + {{(gpu_pkg::DATA_WIDTH-22){dec.immediate[21]}}, dec.immediate};
          ref_gmem[addr] = rs1_val;
          continue; // no rd write
        end
        default: continue;
      endcase

      // Write result
      if (dec.is_alu || dec.is_tid || dec.is_load)
        ref_regs[warp_id][lane][dec.rd] = result;
    end
  endfunction

  // ---- DUT observation: check writeback against reference ----
  task run_phase(uvm_phase phase);
    @(posedge obs_vif.rst_n);

    forever begin
      @(obs_vif.mon_cb);
      if (obs_vif.mon_cb.writeback_valid) begin
        automatic int warp = obs_vif.mon_cb.current_warp_id;
        automatic gpu_pkg::decoded_instr_t dec = obs_vif.mon_cb.current_decoded;
        automatic logic [gpu_pkg::NUM_LANES-1:0] mask = obs_vif.mon_cb.current_active_mask;

        // Execute in reference model
        ref_execute(warp, dec, mask);
        total_instructions++;

        // Compare writeback data for loads and ALU ops
        if (dec.is_alu || dec.is_tid || dec.is_load) begin
          for (int l = 0; l < gpu_pkg::NUM_LANES; l++) begin
            if (mask[l]) begin
              total_checks++;
              if (obs_vif.mon_cb.writeback_data[l] !== ref_regs[warp][l][dec.rd]) begin
                total_errors++;
                `uvm_error("SB", $sformatf(
                  "MISMATCH warp=%0d lane=%0d pc=0x%02h op=%s rd=R%0d: DUT=0x%08h REF=0x%08h",
                  warp, l, obs_vif.mon_cb.current_pc, dec.opcode.name(), dec.rd,
                  obs_vif.mon_cb.writeback_data[l], ref_regs[warp][l][dec.rd]))
              end
            end
          end
        end
      end
    end
  endtask

  // ---- AXI analysis implementations ----
  function void write(axi_slave_seq_item txn);
    // Read transaction captured by monitor
  endfunction

  // Separate write imp for write transactions
  virtual function void write_wr(axi_slave_seq_item txn);
    // Write transaction captured by monitor
  endfunction

  // ---- Report ----
  function void report_phase(uvm_phase phase);
    `uvm_info("SB", $sformatf(
      "\n====== SCOREBOARD REPORT ======\n" +
      "  Instructions executed: %0d\n" +
      "  Total checks:         %0d\n" +
      "  Total errors:         %0d\n" +
      "  Result:               %s\n" +
      "===============================",
      total_instructions, total_checks, total_errors,
      (total_errors == 0) ? "PASS" : "FAIL"), UVM_LOW)
  endfunction

endclass

// Macro for second analysis imp
`uvm_analysis_imp_decl(_wr)
