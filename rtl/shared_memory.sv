//=============================================================================
// shared_memory.sv — 256B banked scratchpad with conflict serialization
//=============================================================================
module shared_memory
  import gpu_pkg::*;
(
  input  logic                          clk,
  input  logic                          rst_n,

  // Request interface (from all lanes)
  input  logic                          req_valid,
  input  logic                          req_wen,         // 0=read, 1=write
  input  logic [DATA_WIDTH-1:0]         req_addr   [NUM_LANES],
  input  logic [DATA_WIDTH-1:0]         req_wdata  [NUM_LANES],
  input  logic [NUM_LANES-1:0]          req_mask,        // which lanes are active

  // Response interface
  output logic [DATA_WIDTH-1:0]         resp_rdata [NUM_LANES],
  output logic                          resp_done,
  output logic                          bank_conflict,
  output logic [1:0]                    num_conflicts    // 0-3 conflict count
);

  // Bank storage: 4 banks x 16 words each
  logic [DATA_WIDTH-1:0] bank_mem [NUM_BANKS][WORDS_PER_BANK];

  // Per-lane bank and word address
  logic [1:0]  lane_bank   [NUM_LANES];
  logic [3:0]  lane_word   [NUM_LANES];

  // Conflict detection
  logic [NUM_LANES-1:0] pending_lanes;
  logic [NUM_LANES-1:0] serviced_lanes;
  logic                 processing;
  logic [1:0]           conflict_count;

  // Compute bank assignments
  always_comb begin
    for (int l = 0; l < NUM_LANES; l++) begin
      // bank_id = (byte_addr / 4) % NUM_BANKS
      lane_bank[l] = req_addr[l][3:2];  // bits [3:2] select bank
      lane_word[l] = req_addr[l][7:4];  // bits [7:4] select word within bank
    end
  end

  // Detect bank conflicts: for each cycle, pick one lane per bank
  logic [NUM_LANES-1:0] cycle_service;
  logic [NUM_BANKS-1:0] bank_used;

  always_comb begin
    cycle_service = '0;
    bank_used     = '0;

    for (int l = 0; l < NUM_LANES; l++) begin
      if (pending_lanes[l] && !bank_used[lane_bank[l]]) begin
        cycle_service[l]          = 1'b1;
        bank_used[lane_bank[l]]   = 1'b1;
      end
    end
  end

  // Count conflicts (number of extra cycles needed)
  always_comb begin
    conflict_count = '0;
    // Count how many lanes map to each bank
    for (int b = 0; b < NUM_BANKS; b++) begin
      automatic logic [2:0] cnt = '0;
      for (int l = 0; l < NUM_LANES; l++) begin
        if (req_mask[l] && lane_bank[l] == b[1:0])
          cnt = cnt + 1;
      end
      if (cnt > 1)
        conflict_count = conflict_count + cnt[1:0] - 2'd1;
    end
  end

  assign bank_conflict = (conflict_count > 0);
  assign num_conflicts = conflict_count;

  // Multi-cycle access FSM
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      pending_lanes <= '0;
      processing    <= 1'b0;
      resp_done     <= 1'b0;
      for (int l = 0; l < NUM_LANES; l++)
        resp_rdata[l] <= '0;
      for (int b = 0; b < NUM_BANKS; b++)
        for (int w = 0; w < WORDS_PER_BANK; w++)
          bank_mem[b][w] <= '0;
    end else begin
      resp_done <= 1'b0;

      if (req_valid && !processing) begin
        // Start new access
        pending_lanes <= req_mask;
        processing    <= 1'b1;
      end

      if (processing) begin
        // Service one lane per bank this cycle
        for (int l = 0; l < NUM_LANES; l++) begin
          if (cycle_service[l]) begin
            if (req_wen) begin
              bank_mem[lane_bank[l]][lane_word[l]] <= req_wdata[l];
            end else begin
              resp_rdata[l] <= bank_mem[lane_bank[l]][lane_word[l]];
            end
          end
        end

        // Update pending
        pending_lanes <= pending_lanes & ~cycle_service;

        // Check if all serviced
        if ((pending_lanes & ~cycle_service) == '0) begin
          processing <= 1'b0;
          resp_done  <= 1'b1;
        end
      end
    end
  end

endmodule
