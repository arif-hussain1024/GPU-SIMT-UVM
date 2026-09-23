// =============================================================================
// filelist.f — Compilation file list for GPU SIMT UVM project
// Usage: vcs -f filelist.f  OR  xrun -f filelist.f
// =============================================================================

// UVM package (if not auto-included by tool)
// -ntb_opts uvm-1.2

// RTL
../rtl/gpu_pkg.sv
../rtl/instruction_memory.sv
../rtl/instruction_decoder.sv
../rtl/alu.sv
../rtl/register_file.sv
../rtl/divergence_stack.sv
../rtl/warp_state.sv
../rtl/warp_scheduler.sv
../rtl/shared_memory.sv
../rtl/memory_coalescer.sv
../rtl/axi_master_if.sv
../rtl/gpu_core.sv

// Testbench interfaces
../tb/gpu_if.sv

// Assertions
../tb/gpu_assertions.sv

// UVM test package (includes all UVM components via `include)
+incdir+../uvm
+incdir+../uvm/gpu_program_agent
+incdir+../uvm/axi_slave_agent
+incdir+../uvm/sequences
+incdir+../uvm/tests
../uvm/gpu_test_pkg.sv

// Top-level testbench
../tb/gpu_tb_top.sv
