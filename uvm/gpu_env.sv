//=============================================================================
// gpu_env.sv — UVM environment
//=============================================================================
class gpu_env extends uvm_env;
  `uvm_component_utils(gpu_env)

  // Agents
  gpu_program_sequencer  prog_sqr;
  gpu_program_driver     prog_drv;
  gpu_program_monitor    prog_mon;

  axi_slave_sequencer    axi_sqr;
  axi_slave_driver       axi_drv;
  axi_slave_monitor      axi_mon;

  // Scoreboard and coverage
  gpu_scoreboard         sb;
  gpu_coverage           cov;

  function new(string name = "gpu_env", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);

    // Build program agent
    prog_sqr = gpu_program_sequencer::type_id::create("prog_sqr", this);
    prog_drv = gpu_program_driver::type_id::create("prog_drv", this);
    prog_mon = gpu_program_monitor::type_id::create("prog_mon", this);

    // Build AXI slave agent
    axi_sqr = axi_slave_sequencer::type_id::create("axi_sqr", this);
    axi_drv = axi_slave_driver::type_id::create("axi_drv", this);
    axi_mon = axi_slave_monitor::type_id::create("axi_mon", this);

    // Build scoreboard and coverage
    sb  = gpu_scoreboard::type_id::create("sb", this);
    cov = gpu_coverage::type_id::create("cov", this);
  endfunction

  function void connect_phase(uvm_phase phase);
    super.connect_phase(phase);

    // Connect program agent
    prog_drv.seq_item_port.connect(prog_sqr.seq_item_export);

    // Connect AXI slave agent
    axi_drv.seq_item_port.connect(axi_sqr.seq_item_export);

    // Connect AXI monitor to scoreboard and coverage
    axi_mon.rd_ap.connect(sb.axi_rd_imp);
    axi_mon.wr_ap.connect(sb.axi_wr_imp);
    axi_mon.rd_ap.connect(cov.analysis_export);
  endfunction

endclass
