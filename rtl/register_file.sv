//=============================================================================
// register_file.sv — Banked register file for all warps and lanes
//=============================================================================
module register_file
  import gpu_pkg::*;
(
  input  logic                         clk,
  input  logic                         rst_n,

  // Read port — all lanes read simultaneously
  input  logic [WARP_ID_WIDTH-1:0]     rd_warp_id,
  input  logic [REG_ADDR_WIDTH-1:0]    rd_rs1_addr,
  input  logic [REG_ADDR_WIDTH-1:0]    rd_rs2_addr,
  output logic [DATA_WIDTH-1:0]        rs1_data [NUM_LANES],
  output logic [DATA_WIDTH-1:0]        rs2_data [NUM_LANES],

  // Write port — all lanes write simultaneously (masked)
  input  logic                         wr_en,
  input  logic [WARP_ID_WIDTH-1:0]     wr_warp_id,
  input  logic [REG_ADDR_WIDTH-1:0]    wr_rd_addr,
  input  logic [DATA_WIDTH-1:0]        wr_data  [NUM_LANES],
  input  logic [NUM_LANES-1:0]         wr_mask          // active lane mask
);

  // Storage: [warp][lane][register]
  logic [DATA_WIDTH-1:0] regs [NUM_WARPS][NUM_LANES][NUM_REGS];

  // Combinational read — all lanes of the selected warp
  always_comb begin
    for (int lane = 0; lane < NUM_LANES; lane++) begin
      rs1_data[lane] = regs[rd_warp_id][lane][rd_rs1_addr];
      rs2_data[lane] = regs[rd_warp_id][lane][rd_rs2_addr];
    end
  end

  // Synchronous masked write
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      for (int w = 0; w < NUM_WARPS; w++)
        for (int l = 0; l < NUM_LANES; l++)
          for (int r = 0; r < NUM_REGS; r++)
            regs[w][l][r] <= '0;
    end else if (wr_en) begin
      for (int lane = 0; lane < NUM_LANES; lane++) begin
        if (wr_mask[lane])
          regs[wr_warp_id][lane][wr_rd_addr] <= wr_data[lane];
      end
    end
  end

endmodule
