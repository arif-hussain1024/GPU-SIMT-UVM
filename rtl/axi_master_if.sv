//=============================================================================
// axi_master_if.sv — AXI4 master: issues single-beat read/write requests
//=============================================================================
module axi_master_if
  import gpu_pkg::*;
(
  input  logic                          clk,
  input  logic                          rst_n,

  // Internal request interface (from coalescer)
  input  logic                          req_valid,
  input  logic                          req_wen,        // 0=read, 1=write
  input  logic [AXI_ADDR_WIDTH-1:0]     req_addr,
  input  logic [AXI_DATA_WIDTH-1:0]     req_wdata,
  output logic [AXI_DATA_WIDTH-1:0]     resp_rdata,
  output logic                          resp_valid,
  input  logic                          resp_ready,

  // AXI4 Master signals — Write Address Channel
  output logic [AXI_ADDR_WIDTH-1:0]     m_axi_awaddr,
  output logic [7:0]                    m_axi_awlen,
  output logic [2:0]                    m_axi_awsize,
  output logic [1:0]                    m_axi_awburst,
  output logic                          m_axi_awvalid,
  input  logic                          m_axi_awready,

  // AXI4 Master signals — Write Data Channel
  output logic [AXI_DATA_WIDTH-1:0]     m_axi_wdata,
  output logic [(AXI_DATA_WIDTH/8)-1:0] m_axi_wstrb,
  output logic                          m_axi_wlast,
  output logic                          m_axi_wvalid,
  input  logic                          m_axi_wready,

  // AXI4 Master signals — Write Response Channel
  input  logic [1:0]                    m_axi_bresp,
  input  logic                          m_axi_bvalid,
  output logic                          m_axi_bready,

  // AXI4 Master signals — Read Address Channel
  output logic [AXI_ADDR_WIDTH-1:0]     m_axi_araddr,
  output logic [7:0]                    m_axi_arlen,
  output logic [2:0]                    m_axi_arsize,
  output logic [1:0]                    m_axi_arburst,
  output logic                          m_axi_arvalid,
  input  logic                          m_axi_arready,

  // AXI4 Master signals — Read Data Channel
  input  logic [AXI_DATA_WIDTH-1:0]     m_axi_rdata,
  input  logic [1:0]                    m_axi_rresp,
  input  logic                          m_axi_rlast,
  input  logic                          m_axi_rvalid,
  output logic                          m_axi_rready
);

  typedef enum logic [2:0] {
    AXI_IDLE,
    AXI_RD_ADDR,
    AXI_RD_DATA,
    AXI_WR_ADDR,
    AXI_WR_DATA,
    AXI_WR_RESP
  } axi_state_t;

  axi_state_t state;

  // Fixed AXI parameters for single-beat transactions
  assign m_axi_awlen   = 8'd0;          // single beat
  assign m_axi_awsize  = 3'b010;        // 4 bytes
  assign m_axi_awburst = 2'b01;         // INCR
  assign m_axi_wstrb   = 4'hF;          // all bytes
  assign m_axi_wlast   = 1'b1;          // single beat = always last
  assign m_axi_arlen   = 8'd0;          // single beat
  assign m_axi_arsize  = 3'b010;        // 4 bytes
  assign m_axi_arburst = 2'b01;         // INCR

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state          <= AXI_IDLE;
      m_axi_awaddr   <= '0;
      m_axi_awvalid  <= 1'b0;
      m_axi_wdata    <= '0;
      m_axi_wvalid   <= 1'b0;
      m_axi_bready   <= 1'b0;
      m_axi_araddr   <= '0;
      m_axi_arvalid  <= 1'b0;
      m_axi_rready   <= 1'b0;
      resp_rdata     <= '0;
      resp_valid     <= 1'b0;
    end else begin
      resp_valid <= 1'b0;

      case (state)
        AXI_IDLE: begin
          if (req_valid && !req_wen) begin
            // Read request
            m_axi_araddr  <= req_addr;
            m_axi_arvalid <= 1'b1;
            state         <= AXI_RD_ADDR;
          end else if (req_valid && req_wen) begin
            // Write request
            m_axi_awaddr  <= req_addr;
            m_axi_awvalid <= 1'b1;
            m_axi_wdata   <= req_wdata;
            m_axi_wvalid  <= 1'b1;
            state         <= AXI_WR_ADDR;
          end
        end

        // ---- Read path ----
        AXI_RD_ADDR: begin
          if (m_axi_arready) begin
            m_axi_arvalid <= 1'b0;
            m_axi_rready  <= 1'b1;
            state         <= AXI_RD_DATA;
          end
        end

        AXI_RD_DATA: begin
          if (m_axi_rvalid) begin
            resp_rdata   <= m_axi_rdata;
            resp_valid   <= 1'b1;
            m_axi_rready <= 1'b0;
            state        <= AXI_IDLE;
          end
        end

        // ---- Write path ----
        AXI_WR_ADDR: begin
          if (m_axi_awready)
            m_axi_awvalid <= 1'b0;
          if (m_axi_wready)
            m_axi_wvalid <= 1'b0;
          if ((!m_axi_awvalid || m_axi_awready) &&
              (!m_axi_wvalid  || m_axi_wready)) begin
            m_axi_awvalid <= 1'b0;
            m_axi_wvalid  <= 1'b0;
            m_axi_bready  <= 1'b1;
            state         <= AXI_WR_RESP;
          end
        end

        AXI_WR_RESP: begin
          if (m_axi_bvalid) begin
            m_axi_bready <= 1'b0;
            resp_valid   <= 1'b1;
            state        <= AXI_IDLE;
          end
        end

        default: state <= AXI_IDLE;
      endcase
    end
  end

endmodule
