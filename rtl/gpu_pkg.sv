//=============================================================================
// gpu_pkg.sv — Parameters, typedefs, enums for GPU SIMT Core
//=============================================================================
package gpu_pkg;

  // -------------------------------------------------------------------------
  // Core parameters
  // -------------------------------------------------------------------------
  parameter NUM_WARPS          = 2;
  parameter NUM_LANES          = 4;
  parameter DATA_WIDTH         = 32;
  parameter NUM_REGS           = 8;
  parameter SHARED_MEM_SIZE    = 256;   // bytes
  parameter NUM_BANKS          = 4;
  parameter COALESCE_LINE_SIZE = 16;    // bytes per coalesced block
  parameter IMEM_DEPTH         = 256;
  parameter AXI_ADDR_WIDTH     = 32;
  parameter AXI_DATA_WIDTH     = 32;

  // -------------------------------------------------------------------------
  // Derived parameters
  // -------------------------------------------------------------------------
  parameter WARP_ID_WIDTH   = $clog2(NUM_WARPS);     // 1
  parameter LANE_ID_WIDTH   = $clog2(NUM_LANES);     // 2
  parameter REG_ADDR_WIDTH  = $clog2(NUM_REGS);      // 3
  parameter IMEM_ADDR_WIDTH = $clog2(IMEM_DEPTH);    // 8
  parameter TOTAL_THREADS   = NUM_WARPS * NUM_LANES;  // 8
  parameter BANK_DEPTH      = SHARED_MEM_SIZE / NUM_BANKS; // 64 bytes per bank
  parameter WORDS_PER_BANK  = BANK_DEPTH / (DATA_WIDTH/8); // 16 words per bank
  parameter DIV_STACK_DEPTH = 4;
  parameter MAX_STARVATION  = 64;

  // -------------------------------------------------------------------------
  // Opcode enumeration (4-bit)
  // -------------------------------------------------------------------------
  typedef enum logic [3:0] {
    OP_NOP  = 4'h0,
    OP_ADD  = 4'h1,
    OP_SUB  = 4'h2,
    OP_MUL  = 4'h3,
    OP_AND  = 4'h4,
    OP_SLT  = 4'h5,
    OP_ADDI = 4'h6,
    OP_LDG  = 4'h7,
    OP_STG  = 4'h8,
    OP_LDS  = 4'h9,
    OP_STS  = 4'hA,
    OP_BEQ  = 4'hB,
    OP_BNE  = 4'hC,
    OP_BAR  = 4'hD,
    OP_HALT = 4'hE,
    OP_TID  = 4'hF
  } opcode_t;

  // -------------------------------------------------------------------------
  // Instruction type
  // -------------------------------------------------------------------------
  typedef enum logic [2:0] {
    ITYPE_R    = 3'd0,
    ITYPE_I    = 3'd1,
    ITYPE_S    = 3'd2,
    ITYPE_B    = 3'd3,
    ITYPE_CTRL = 3'd4
  } itype_t;

  // -------------------------------------------------------------------------
  // Master FSM states
  // -------------------------------------------------------------------------
  typedef enum logic [3:0] {
    ST_IDLE      = 4'd0,
    ST_SCHEDULE  = 4'd1,
    ST_FETCH     = 4'd2,
    ST_DECODE    = 4'd3,
    ST_EXECUTE   = 4'd4,
    ST_MEM_REQ   = 4'd5,
    ST_MEM_WAIT  = 4'd6,
    ST_WRITEBACK = 4'd7,
    ST_DIVERGE   = 4'd8,
    ST_BARRIER   = 4'd9
  } fsm_state_t;

  // -------------------------------------------------------------------------
  // Decoded instruction bundle
  // -------------------------------------------------------------------------
  typedef struct packed {
    opcode_t                      opcode;
    logic [REG_ADDR_WIDTH-1:0]    rd;
    logic [REG_ADDR_WIDTH-1:0]    rs1;
    logic [REG_ADDR_WIDTH-1:0]    rs2;
    logic signed [21:0]           immediate;
    itype_t                       itype;
    logic                         is_memory;
    logic                         is_branch;
    logic                         is_barrier;
    logic                         is_halt;
    logic                         is_global_mem;
    logic                         is_shared_mem;
    logic                         is_load;
    logic                         is_store;
    logic                         is_alu;
    logic                         is_tid;
  } decoded_instr_t;

  // -------------------------------------------------------------------------
  // Divergence stack entry
  // -------------------------------------------------------------------------
  typedef struct packed {
    logic [IMEM_ADDR_WIDTH-1:0]   reconverge_pc;
    logic [NUM_LANES-1:0]         pending_mask;
  } div_stack_entry_t;

  // -------------------------------------------------------------------------
  // Helper function: build a 32-bit instruction word
  // -------------------------------------------------------------------------
  function automatic logic [31:0] encode_r_type(
    opcode_t op, logic [2:0] rd, logic [2:0] rs1, logic [2:0] rs2
  );
    return {op, rd, rs1, rs2, 19'b0};
  endfunction

  function automatic logic [31:0] encode_i_type(
    opcode_t op, logic [2:0] rd, logic [2:0] rs1, logic signed [21:0] imm
  );
    return {op, rd, rs1, imm};
  endfunction

  function automatic logic [31:0] encode_s_type(
    opcode_t op, logic [2:0] rs_data, logic [2:0] rs_base, logic signed [21:0] imm
  );
    return {op, rs_data, rs_base, imm};
  endfunction

  function automatic logic [31:0] encode_b_type(
    opcode_t op, logic [2:0] rs1, logic [2:0] rs2, logic signed [21:0] offset
  );
    return {op, rs1, rs2, offset};
  endfunction

  function automatic logic [31:0] encode_ctrl(opcode_t op);
    return {op, 28'b0};
  endfunction

endpackage
