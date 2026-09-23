//=============================================================================
// warp_scheduler.sv — Round-robin scheduler among ready warps
//=============================================================================
module warp_scheduler
  import gpu_pkg::*;
(
  input  logic                         clk,
  input  logic                         rst_n,

  // Per-warp ready signals
  input  logic [NUM_WARPS-1:0]         warp_ready,

  // Schedule request
  input  logic                         schedule_en,

  // Selected warp output
  output logic [WARP_ID_WIDTH-1:0]     selected_warp,
  output logic                         warp_valid,

  // Status
  output logic                         all_halted
);

  logic [WARP_ID_WIDTH-1:0] last_scheduled;
  logic [WARP_ID_WIDTH-1:0] next_warp;
  logic                     found;

  assign all_halted = (warp_ready == '0);

  // Round-robin selection
  always_comb begin
    found     = 1'b0;
    next_warp = last_scheduled;

    // Search from last_scheduled+1, wrapping around
    for (int i = 0; i < NUM_WARPS; i++) begin
      automatic logic [WARP_ID_WIDTH-1:0] candidate;
      candidate = (last_scheduled + 1 + i) % NUM_WARPS;
      if (!found && warp_ready[candidate]) begin
        next_warp = candidate;
        found     = 1'b1;
      end
    end
  end

  assign selected_warp = next_warp;
  assign warp_valid    = found;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n)
      last_scheduled <= '0;
    else if (schedule_en && found)
      last_scheduled <= next_warp;
  end

endmodule
