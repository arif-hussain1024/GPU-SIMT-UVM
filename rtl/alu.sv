//=============================================================================
// alu.sv — Combinational ALU for one SIMT lane
//=============================================================================
module alu
  import gpu_pkg::*;
(
  input  logic [DATA_WIDTH-1:0]       operand_a,   // rs1 data
  input  logic [DATA_WIDTH-1:0]       operand_b,   // rs2 data or immediate
  input  opcode_t                     opcode,
  output logic [DATA_WIDTH-1:0]       result,
  output logic                        cmp_result   // comparison output for branches
);

  logic signed [DATA_WIDTH-1:0] signed_a, signed_b;
  assign signed_a = $signed(operand_a);
  assign signed_b = $signed(operand_b);

  always_comb begin
    result     = '0;
    cmp_result = 1'b0;

    case (opcode)
      OP_ADD, OP_ADDI: result = operand_a + operand_b;
      OP_SUB:          result = operand_a - operand_b;
      OP_MUL:          result = operand_a * operand_b;  // lower 32 bits
      OP_AND:          result = operand_a & operand_b;
      OP_SLT:          result = (signed_a < signed_b) ? 32'd1 : 32'd0;
      OP_BEQ: begin
        cmp_result = (operand_a == operand_b);
        result     = '0;
      end
      OP_BNE: begin
        cmp_result = (operand_a != operand_b);
        result     = '0;
      end
      default:         result = '0;
    endcase
  end

endmodule
