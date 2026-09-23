//=============================================================================
// warp_state.sv — Per-warp state: PC, active mask, control flags
//=============================================================================
module warp_state
  import gpu_pkg::*;
(
  input  logic                         clk,
  input  logic                         rst_n,

  // PC control
  input  logic                         pc_wen,
  input  logic [IMEM_ADDR_WIDTH-1:0]   pc_next,
  output logic [IMEM_ADDR_WIDTH-1:0]   pc,

  // Active mask control
  input  logic                         mask_wen,
  input  logic [NUM_LANES-1:0]         mask_next,
  output logic [NUM_LANES-1:0]         active_mask,

  // Control flags
  input  logic                         set_barrier,
  input  logic                         clr_barrier,
  input  logic                         set_halted,
  input  logic                         set_mem_stall,
  input  logic                         clr_mem_stall,

  output logic                         barrier_pending,
  output logic                         halted,
  output logic                         mem_stall,
  output logic                         ready
);

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      pc              <= '0;
      active_mask     <= {NUM_LANES{1'b1}};  // all lanes active
      barrier_pending <= 1'b0;
      halted          <= 1'b0;
      mem_stall       <= 1'b0;
    end else begin
      if (pc_wen)       pc          <= pc_next;
      if (mask_wen)     active_mask <= mask_next;
      if (set_barrier)  barrier_pending <= 1'b1;
      if (clr_barrier)  barrier_pending <= 1'b0;
      if (set_halted)   halted          <= 1'b1;
      if (set_mem_stall) mem_stall      <= 1'b1;
      if (clr_mem_stall) mem_stall      <= 1'b0;
    end
  end

  assign ready = !mem_stall && !barrier_pending && !halted;

endmodule
