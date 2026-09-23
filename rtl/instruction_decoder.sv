//=============================================================================
// instruction_decoder.sv — Combinational instruction decoder
//=============================================================================
module instruction_decoder
  import gpu_pkg::*;
(
  input  logic [DATA_WIDTH-1:0]  instr,
  output decoded_instr_t         decoded
);

  // Extract fields
  opcode_t                    opcode;
  logic [REG_ADDR_WIDTH-1:0]  rd, rs1, rs2;
  logic signed [21:0]         imm;

  assign opcode = opcode_t'(instr[31:28]);
  assign rd     = instr[27:25];
  assign rs1    = instr[24:22];
  assign rs2    = instr[21:19];
  assign imm    = instr[21:0];

  always_comb begin
    decoded = '0;

    decoded.opcode    = opcode;
    decoded.rd        = rd;
    decoded.rs1       = rs1;
    decoded.immediate = imm;

    case (opcode)
      // R-type: ADD, SUB, MUL, AND, SLT
      OP_ADD, OP_SUB, OP_MUL, OP_AND, OP_SLT: begin
        decoded.itype  = ITYPE_R;
        decoded.rs2    = rs2;
        decoded.is_alu = 1'b1;
      end

      // I-type: ADDI
      OP_ADDI: begin
        decoded.itype  = ITYPE_I;
        decoded.is_alu = 1'b1;
      end

      // I-type loads: LDG, LDS
      OP_LDG: begin
        decoded.itype         = ITYPE_I;
        decoded.is_memory     = 1'b1;
        decoded.is_global_mem = 1'b1;
        decoded.is_load       = 1'b1;
      end

      OP_LDS: begin
        decoded.itype         = ITYPE_I;
        decoded.is_memory     = 1'b1;
        decoded.is_shared_mem = 1'b1;
        decoded.is_load       = 1'b1;
      end

      // S-type stores: STG, STS
      OP_STG: begin
        decoded.itype         = ITYPE_S;
        decoded.rs2           = rs1;       // rs_base is in [24:22]
        decoded.rs1           = rd;        // rs_data is in [27:25] — remap for store
        decoded.is_memory     = 1'b1;
        decoded.is_global_mem = 1'b1;
        decoded.is_store      = 1'b1;
      end

      OP_STS: begin
        decoded.itype         = ITYPE_S;
        decoded.rs2           = rs1;       // rs_base
        decoded.rs1           = rd;        // rs_data
        decoded.is_memory     = 1'b1;
        decoded.is_shared_mem = 1'b1;
        decoded.is_store      = 1'b1;
      end

      // B-type branches: BEQ, BNE
      OP_BEQ, OP_BNE: begin
        decoded.itype     = ITYPE_B;
        decoded.rs2       = rs2;
        decoded.is_branch = 1'b1;
      end

      // Control: NOP, BAR, HALT
      OP_NOP: begin
        decoded.itype = ITYPE_CTRL;
      end

      OP_BAR: begin
        decoded.itype      = ITYPE_CTRL;
        decoded.is_barrier = 1'b1;
      end

      OP_HALT: begin
        decoded.itype   = ITYPE_CTRL;
        decoded.is_halt = 1'b1;
      end

      // TID: Rd = thread_id
      OP_TID: begin
        decoded.itype  = ITYPE_I;
        decoded.is_tid = 1'b1;
      end

      default: begin
        decoded.itype = ITYPE_CTRL;
      end
    endcase
  end

endmodule
