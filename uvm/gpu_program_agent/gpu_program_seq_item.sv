//=============================================================================
// gpu_program_seq_item.sv — Sequence item: a complete GPU program
//=============================================================================
class gpu_program_seq_item extends uvm_sequence_item;
  `uvm_object_utils(gpu_program_seq_item)

  // Program data: array of 32-bit instructions
  rand logic [31:0] instructions[];
  rand int unsigned num_instructions;

  // Constraints
  constraint c_size {
    num_instructions inside {[1:128]};
    instructions.size() == num_instructions;
  }

  // Every program must end with HALT for both warps
  constraint c_halt_termination {
    // Last instruction must be HALT (4'hE in bits [31:28])
    instructions[num_instructions-1][31:28] == 4'hE;
  }

  function new(string name = "gpu_program_seq_item");
    super.new(name);
  endfunction

  function string convert2string();
    string s;
    s = $sformatf("GPU Program: %0d instructions\n", num_instructions);
    for (int i = 0; i < num_instructions && i < 16; i++)
      s = {s, $sformatf("  [%3d] 0x%08h\n", i, instructions[i])};
    if (num_instructions > 16)
      s = {s, $sformatf("  ... (%0d more)\n", num_instructions - 16)};
    return s;
  endfunction

  function void do_copy(uvm_object rhs);
    gpu_program_seq_item rhs_;
    super.do_copy(rhs);
    if (!$cast(rhs_, rhs))
      `uvm_fatal("CAST", "Failed cast in do_copy")
    num_instructions = rhs_.num_instructions;
    instructions = new[rhs_.num_instructions];
    foreach (rhs_.instructions[i])
      instructions[i] = rhs_.instructions[i];
  endfunction

endclass
