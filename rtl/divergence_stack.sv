//=============================================================================
// divergence_stack.sv — Per-warp divergence stack for SIMT reconvergence
//=============================================================================
module divergence_stack
  import gpu_pkg::*;
(
  input  logic                         clk,
  input  logic                         rst_n,

  // Push interface
  input  logic                         push,
  input  logic [IMEM_ADDR_WIDTH-1:0]   push_reconverge_pc,
  input  logic [NUM_LANES-1:0]         push_pending_mask,

  // Pop interface
  input  logic                         pop,
  output logic [IMEM_ADDR_WIDTH-1:0]   top_reconverge_pc,
  output logic [NUM_LANES-1:0]         top_pending_mask,

  // Status
  output logic                         empty,
  output logic                         full,
  output logic [$clog2(DIV_STACK_DEPTH):0] depth
);

  // Stack storage
  div_stack_entry_t stack [DIV_STACK_DEPTH];
  logic [$clog2(DIV_STACK_DEPTH):0] sp;  // stack pointer (points to next free)

  assign empty = (sp == '0);
  assign full  = (sp == DIV_STACK_DEPTH[$clog2(DIV_STACK_DEPTH):0]);
  assign depth = sp;

  // Top-of-stack read (combinational)
  assign top_reconverge_pc = empty ? '0 : stack[sp-1].reconverge_pc;
  assign top_pending_mask  = empty ? '0 : stack[sp-1].pending_mask;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      sp <= '0;
      for (int i = 0; i < DIV_STACK_DEPTH; i++)
        stack[i] <= '0;
    end else begin
      if (push && !full) begin
        stack[sp].reconverge_pc <= push_reconverge_pc;
        stack[sp].pending_mask  <= push_pending_mask;
        sp <= sp + 1'b1;
      end else if (pop && !empty) begin
        sp <= sp - 1'b1;
      end
    end
  end

endmodule
