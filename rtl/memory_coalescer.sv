//=============================================================================
// memory_coalescer.sv — Groups per-lane addresses into minimal AXI bursts
//=============================================================================
module memory_coalescer
  import gpu_pkg::*;
(
  input  logic                          clk,
  input  logic                          rst_n,

  // Lane request interface
  input  logic                          req_valid,
  input  logic                          req_wen,         // 0=read, 1=write
  input  logic [AXI_ADDR_WIDTH-1:0]     lane_addr  [NUM_LANES],
  input  logic [DATA_WIDTH-1:0]         lane_wdata [NUM_LANES],
  input  logic [NUM_LANES-1:0]          lane_mask,       // active lanes

  // Lane response interface
  output logic [DATA_WIDTH-1:0]         lane_rdata [NUM_LANES],
  output logic                          coalesce_done,

  // Coalescing stats
  output logic [2:0]                    coalesce_count,   // 1-4 transactions
  output logic                          fully_coalesced,  // count == 1

  // AXI master request interface
  output logic                          axi_req_valid,
  output logic                          axi_req_wen,
  output logic [AXI_ADDR_WIDTH-1:0]     axi_req_addr,
  output logic [AXI_DATA_WIDTH-1:0]     axi_req_wdata,
  input  logic [AXI_DATA_WIDTH-1:0]     axi_resp_rdata,
  input  logic                          axi_resp_valid,
  output logic                          axi_resp_ready
);

  // -------------------------------------------------------------------------
  // Coalescing logic: find unique word addresses among active lanes
  // -------------------------------------------------------------------------

  typedef enum logic [2:0] {
    COAL_IDLE,
    COAL_ANALYZE,
    COAL_ISSUE,
    COAL_WAIT,
    COAL_DISTRIBUTE,
    COAL_DONE
  } coal_state_t;

  coal_state_t state;

  // Unique address tracking
  logic [AXI_ADDR_WIDTH-1:0]  unique_addrs   [NUM_LANES];
  logic [NUM_LANES-1:0]       unique_valid;
  logic [2:0]                 num_unique;

  // Per unique address: which lanes map to it
  logic [NUM_LANES-1:0]       addr_lane_map  [NUM_LANES];

  // Current transaction index
  logic [2:0]                 txn_idx;

  // Stored request
  logic [AXI_ADDR_WIDTH-1:0]  stored_addr    [NUM_LANES];
  logic [DATA_WIDTH-1:0]      stored_wdata   [NUM_LANES];
  logic [NUM_LANES-1:0]       stored_mask;
  logic                       stored_wen;

  // Read data buffer
  logic [DATA_WIDTH-1:0]      rdata_buf      [NUM_LANES];

  assign fully_coalesced = (coalesce_count == 3'd1);

  // -------------------------------------------------------------------------
  // Analyze: find unique addresses
  // -------------------------------------------------------------------------
  logic [AXI_ADDR_WIDTH-1:0]  analyze_addrs  [NUM_LANES];
  logic [NUM_LANES-1:0]       analyze_valid;
  logic [NUM_LANES-1:0]       analyze_map    [NUM_LANES];
  logic [2:0]                 analyze_count;

  always_comb begin
    analyze_valid = '0;
    analyze_count = '0;
    for (int i = 0; i < NUM_LANES; i++) begin
      analyze_addrs[i] = '0;
      analyze_map[i]   = '0;
    end

    for (int l = 0; l < NUM_LANES; l++) begin
      if (stored_mask[l]) begin
        // Check if this address already seen
        automatic logic found = 1'b0;
        for (int u = 0; u < NUM_LANES; u++) begin
          if (analyze_valid[u] && analyze_addrs[u] == stored_addr[l]) begin
            analyze_map[u][l] = 1'b1;
            found = 1'b1;
          end
        end
        if (!found) begin
          // New unique address
          analyze_addrs[analyze_count] = stored_addr[l];
          analyze_valid[analyze_count] = 1'b1;
          analyze_map[analyze_count][l] = 1'b1;
          analyze_count = analyze_count + 3'd1;
        end
      end
    end
  end

  // -------------------------------------------------------------------------
  // State machine
  // -------------------------------------------------------------------------
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state           <= COAL_IDLE;
      coalesce_done   <= 1'b0;
      coalesce_count  <= '0;
      axi_req_valid   <= 1'b0;
      axi_req_wen     <= 1'b0;
      axi_req_addr    <= '0;
      axi_req_wdata   <= '0;
      axi_resp_ready  <= 1'b0;
      txn_idx         <= '0;
      num_unique      <= '0;
      stored_mask     <= '0;
      stored_wen      <= 1'b0;
      for (int i = 0; i < NUM_LANES; i++) begin
        stored_addr[i]   <= '0;
        stored_wdata[i]  <= '0;
        unique_addrs[i]  <= '0;
        unique_valid[i]  <= 1'b0;
        addr_lane_map[i] <= '0;
        rdata_buf[i]     <= '0;
        lane_rdata[i]    <= '0;
      end
    end else begin
      coalesce_done <= 1'b0;

      case (state)
        COAL_IDLE: begin
          axi_req_valid <= 1'b0;
          if (req_valid) begin
            // Capture request
            for (int l = 0; l < NUM_LANES; l++) begin
              stored_addr[l]  <= lane_addr[l];
              stored_wdata[l] <= lane_wdata[l];
            end
            stored_mask <= lane_mask;
            stored_wen  <= req_wen;
            state       <= COAL_ANALYZE;
          end
        end

        COAL_ANALYZE: begin
          // Latch analysis results
          num_unique     <= analyze_count;
          coalesce_count <= analyze_count;
          for (int i = 0; i < NUM_LANES; i++) begin
            unique_addrs[i]  <= analyze_addrs[i];
            unique_valid[i]  <= analyze_valid[i];
            addr_lane_map[i] <= analyze_map[i];
          end
          txn_idx <= '0;
          state   <= COAL_ISSUE;
        end

        COAL_ISSUE: begin
          if (txn_idx < num_unique) begin
            axi_req_valid <= 1'b1;
            axi_req_wen   <= stored_wen;
            axi_req_addr  <= unique_addrs[txn_idx];
            // For writes, pick the first lane's data that maps to this address
            if (stored_wen) begin
              for (int l = 0; l < NUM_LANES; l++) begin
                if (addr_lane_map[txn_idx][l]) begin
                  axi_req_wdata <= stored_wdata[l];
                  break;
                end
              end
            end
            state <= COAL_WAIT;
          end else begin
            state <= COAL_DONE;
          end
        end

        COAL_WAIT: begin
          axi_resp_ready <= 1'b1;
          if (axi_resp_valid) begin
            axi_req_valid  <= 1'b0;
            axi_resp_ready <= 1'b0;
            // Distribute read data to all lanes mapping to this address
            if (!stored_wen) begin
              for (int l = 0; l < NUM_LANES; l++) begin
                if (addr_lane_map[txn_idx][l])
                  rdata_buf[l] <= axi_resp_rdata;
              end
            end
            txn_idx <= txn_idx + 3'd1;
            state   <= COAL_ISSUE;
          end
        end

        COAL_DONE: begin
          // Output read data
          for (int l = 0; l < NUM_LANES; l++)
            lane_rdata[l] <= rdata_buf[l];
          coalesce_done <= 1'b1;
          state         <= COAL_IDLE;
        end

        default: state <= COAL_IDLE;
      endcase
    end
  end

endmodule
