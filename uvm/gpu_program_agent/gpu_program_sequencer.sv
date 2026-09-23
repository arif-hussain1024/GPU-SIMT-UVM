//=============================================================================
// gpu_program_sequencer.sv
//=============================================================================
class gpu_program_sequencer extends uvm_sequencer #(gpu_program_seq_item);
  `uvm_component_utils(gpu_program_sequencer)

  function new(string name = "gpu_program_sequencer", uvm_component parent = null);
    super.new(name, parent);
  endfunction
endclass
