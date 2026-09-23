//=============================================================================
// gpu_tb_top.sv — Top-level testbench for GPU SIMT core
//=============================================================================
`timescale 1ns/1ps

module gpu_tb_top;
  import uvm_pkg::*;
  import gpu_pkg::*;
  import gpu_test_pkg::*;

  // ---- Clock generation ----
  logic clk;
  logic rst_n;

  initial clk = 0;
  always #5 clk = ~clk;  // 100 MHz

  // ---- Reset ----
  initial begin
    rst_n = 1'b0;
    repeat (10) @(posedge clk);
    rst_n = 1'b1;
  end

  // ---- Interfaces ----
  gpu_imem_if imem_if (.clk(clk), .rst_n(rst_n));
  gpu_axi_if  axi_if  (.clk(clk), .rst_n(rst_n));
  gpu_obs_if  obs_if  (.clk(clk), .rst_n(rst_n));

  // ---- DUT ----
  gpu_core u_dut (
    .clk             (clk),
    .rst_n           (rst_n),

    // Instruction memory write
    .imem_wen        (imem_if.wen),
    .imem_waddr      (imem_if.waddr),
    .imem_wdata      (imem_if.wdata),

    // AXI master
    .m_axi_awaddr    (axi_if.awaddr),
    .m_axi_awlen     (axi_if.awlen),
    .m_axi_awsize    (axi_if.awsize),
    .m_axi_awburst   (axi_if.awburst),
    .m_axi_awvalid   (axi_if.awvalid),
    .m_axi_awready   (axi_if.awready),
    .m_axi_wdata     (axi_if.wdata),
    .m_axi_wstrb     (axi_if.wstrb),
    .m_axi_wlast     (axi_if.wlast),
    .m_axi_wvalid    (axi_if.wvalid),
    .m_axi_wready    (axi_if.wready),
    .m_axi_bresp     (axi_if.bresp),
    .m_axi_bvalid    (axi_if.bvalid),
    .m_axi_bready    (axi_if.bready),
    .m_axi_araddr    (axi_if.araddr),
    .m_axi_arlen     (axi_if.arlen),
    .m_axi_arsize    (axi_if.arsize),
    .m_axi_arburst   (axi_if.arburst),
    .m_axi_arvalid   (axi_if.arvalid),
    .m_axi_arready   (axi_if.arready),
    .m_axi_rdata     (axi_if.rdata),
    .m_axi_rresp     (axi_if.rresp),
    .m_axi_rlast     (axi_if.rlast),
    .m_axi_rvalid    (axi_if.rvalid),
    .m_axi_rready    (axi_if.rready),

    // Observation
    .core_halted         (obs_if.core_halted),
    .fsm_state           (obs_if.fsm_state),
    .current_warp_id     (obs_if.current_warp_id),
    .current_active_mask (obs_if.current_active_mask),
    .current_pc          (obs_if.current_pc),
    .current_decoded     (obs_if.current_decoded),
    .obs_coalesce_count  (obs_if.coalesce_count),
    .obs_bank_conflict   (obs_if.bank_conflict),
    .obs_barrier_release (obs_if.barrier_release),
    .obs_warp_halted     (obs_if.warp_halted),
    .obs_writeback_valid (obs_if.writeback_valid),
    .obs_writeback_data  (obs_if.writeback_data)
  );

  // ---- UVM config_db ----
  initial begin
    uvm_config_db#(virtual gpu_imem_if)::set(null, "*", "imem_vif", imem_if);
    uvm_config_db#(virtual gpu_axi_if)::set(null, "*", "axi_vif", axi_if);
    uvm_config_db#(virtual gpu_obs_if)::set(null, "*", "obs_vif", obs_if);
  end

  // ---- Run UVM ----
  initial begin
    run_test();
  end

  // ---- Timeout ----
  initial begin
    #1_000_000;
    `uvm_fatal("TIMEOUT", "Simulation timed out after 1ms")
  end

  // ---- Waveform dump ----
  initial begin
    $dumpfile("gpu_sim.vcd");
    $dumpvars(0, gpu_tb_top);
  end

endmodule
