//=============================================================================
// instruction_memory.sv — Shared instruction store for all warps
//=============================================================================
module instruction_memory
  import gpu_pkg::*;
(
  input  logic                        clk,
  input  logic                        rst_n,

  // Write port (testbench loads programs)
  input  logic                        wen,
  input  logic [IMEM_ADDR_WIDTH-1:0]  waddr,
  input  logic [DATA_WIDTH-1:0]       wdata,

  // Read port (fetch stage)
  input  logic [IMEM_ADDR_WIDTH-1:0]  raddr,
  output logic [DATA_WIDTH-1:0]       rdata
);

  // Storage
  logic [DATA_WIDTH-1:0] mem [IMEM_DEPTH];

  // Synchronous write
  always_ff @(posedge clk) begin
    if (wen)
      mem[waddr] <= wdata;
  end

  // Combinational read
  assign rdata = mem[raddr];

  // Initialize to NOP on reset
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      for (int i = 0; i < IMEM_DEPTH; i++)
        mem[i] <= {OP_NOP, 28'b0};  // NOP
    end
  end

endmodule
