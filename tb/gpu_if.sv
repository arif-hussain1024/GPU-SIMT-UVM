//=============================================================================
// gpu_if.sv — Interfaces for GPU testbench
//=============================================================================
import gpu_pkg::*;

// ---- Clock / Reset interface ----
interface gpu_clk_if;
  logic clk;
  logic rst_n;

  modport dut (input clk, input rst_n);
  modport tb  (output clk, output rst_n);
endinterface

// ---- Instruction Memory Write interface (testbench → DUT) ----
interface gpu_imem_if (input logic clk, input logic rst_n);
  logic                       wen;
  logic [IMEM_ADDR_WIDTH-1:0] waddr;
  logic [DATA_WIDTH-1:0]      wdata;

  modport driver (output wen, output waddr, output wdata);
  modport dut    (input  wen, input  waddr, input  wdata);

  clocking drv_cb @(posedge clk);
    default input #1 output #1;
    output wen, waddr, wdata;
  endclocking

  modport drv_mp (clocking drv_cb, input rst_n);
endinterface

// ---- AXI4 Slave interface (DUT master → TB slave) ----
interface gpu_axi_if (input logic clk, input logic rst_n);
  // Write address channel
  logic [AXI_ADDR_WIDTH-1:0]     awaddr;
  logic [7:0]                    awlen;
  logic [2:0]                    awsize;
  logic [1:0]                    awburst;
  logic                          awvalid;
  logic                          awready;

  // Write data channel
  logic [AXI_DATA_WIDTH-1:0]     wdata;
  logic [(AXI_DATA_WIDTH/8)-1:0] wstrb;
  logic                          wlast;
  logic                          wvalid;
  logic                          wready;

  // Write response channel
  logic [1:0]                    bresp;
  logic                          bvalid;
  logic                          bready;

  // Read address channel
  logic [AXI_ADDR_WIDTH-1:0]     araddr;
  logic [7:0]                    arlen;
  logic [2:0]                    arsize;
  logic [1:0]                    arburst;
  logic                          arvalid;
  logic                          arready;

  // Read data channel
  logic [AXI_DATA_WIDTH-1:0]     rdata;
  logic [1:0]                    rresp;
  logic                          rlast;
  logic                          rvalid;
  logic                          rready;

  // Slave driving clocking block
  clocking slv_cb @(posedge clk);
    default input #1 output #1;
    input  awaddr, awlen, awsize, awburst, awvalid;
    output awready;
    input  wdata, wstrb, wlast, wvalid;
    output wready;
    output bresp, bvalid;
    input  bready;
    input  araddr, arlen, arsize, arburst, arvalid;
    output arready;
    output rdata, rresp, rlast, rvalid;
    input  rready;
  endclocking

  // Monitor clocking block
  clocking mon_cb @(posedge clk);
    default input #1;
    input awaddr, awlen, awvalid, awready;
    input wdata, wstrb, wlast, wvalid, wready;
    input bresp, bvalid, bready;
    input araddr, arlen, arvalid, arready;
    input rdata, rresp, rlast, rvalid, rready;
  endclocking

  modport slave   (clocking slv_cb, input rst_n);
  modport monitor (clocking mon_cb, input rst_n);
endinterface

// ---- DUT Observation interface ----
interface gpu_obs_if (input logic clk, input logic rst_n);
  logic                          core_halted;
  fsm_state_t                    fsm_state;
  logic [WARP_ID_WIDTH-1:0]      current_warp_id;
  logic [NUM_LANES-1:0]          current_active_mask;
  logic [IMEM_ADDR_WIDTH-1:0]    current_pc;
  decoded_instr_t                current_decoded;
  logic [2:0]                    coalesce_count;
  logic                          bank_conflict;
  logic                          barrier_release;
  logic [NUM_WARPS-1:0]          warp_halted;
  logic                          writeback_valid;
  logic [DATA_WIDTH-1:0]         writeback_data [NUM_LANES];

  clocking mon_cb @(posedge clk);
    default input #1;
    input core_halted, fsm_state, current_warp_id, current_active_mask;
    input current_pc, current_decoded, coalesce_count, bank_conflict;
    input barrier_release, warp_halted, writeback_valid, writeback_data;
  endclocking

  modport monitor (clocking mon_cb, input rst_n);
endinterface
