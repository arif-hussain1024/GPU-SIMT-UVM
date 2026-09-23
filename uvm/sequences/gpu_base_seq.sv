//=============================================================================
// gpu_base_seq.sv — Base sequence with instruction encoding helpers
//=============================================================================
class gpu_base_seq extends uvm_sequence #(gpu_program_seq_item);
  `uvm_object_utils(gpu_base_seq)

  // Instruction buffer
  logic [31:0] prog[$];

  function new(string name = "gpu_base_seq");
    super.new(name);
  endfunction

  // ---- Instruction encoding helpers ----
  function void emit_nop();
    prog.push_back(gpu_pkg::encode_ctrl(gpu_pkg::OP_NOP));
  endfunction

  function void emit_add(int rd, int rs1, int rs2);
    prog.push_back(gpu_pkg::encode_r_type(gpu_pkg::OP_ADD, rd[2:0], rs1[2:0], rs2[2:0]));
  endfunction

  function void emit_sub(int rd, int rs1, int rs2);
    prog.push_back(gpu_pkg::encode_r_type(gpu_pkg::OP_SUB, rd[2:0], rs1[2:0], rs2[2:0]));
  endfunction

  function void emit_mul(int rd, int rs1, int rs2);
    prog.push_back(gpu_pkg::encode_r_type(gpu_pkg::OP_MUL, rd[2:0], rs1[2:0], rs2[2:0]));
  endfunction

  function void emit_and(int rd, int rs1, int rs2);
    prog.push_back(gpu_pkg::encode_r_type(gpu_pkg::OP_AND, rd[2:0], rs1[2:0], rs2[2:0]));
  endfunction

  function void emit_slt(int rd, int rs1, int rs2);
    prog.push_back(gpu_pkg::encode_r_type(gpu_pkg::OP_SLT, rd[2:0], rs1[2:0], rs2[2:0]));
  endfunction

  function void emit_addi(int rd, int rs1, int imm);
    prog.push_back(gpu_pkg::encode_i_type(gpu_pkg::OP_ADDI, rd[2:0], rs1[2:0], imm[21:0]));
  endfunction

  function void emit_ldg(int rd, int rs1, int imm);
    prog.push_back(gpu_pkg::encode_i_type(gpu_pkg::OP_LDG, rd[2:0], rs1[2:0], imm[21:0]));
  endfunction

  function void emit_stg(int rs_data, int rs_base, int imm);
    prog.push_back(gpu_pkg::encode_s_type(gpu_pkg::OP_STG, rs_data[2:0], rs_base[2:0], imm[21:0]));
  endfunction

  function void emit_lds(int rd, int rs1, int imm);
    prog.push_back(gpu_pkg::encode_i_type(gpu_pkg::OP_LDS, rd[2:0], rs1[2:0], imm[21:0]));
  endfunction

  function void emit_sts(int rs_data, int rs_base, int imm);
    prog.push_back(gpu_pkg::encode_s_type(gpu_pkg::OP_STS, rs_data[2:0], rs_base[2:0], imm[21:0]));
  endfunction

  function void emit_beq(int rs1, int rs2, int offset);
    prog.push_back(gpu_pkg::encode_b_type(gpu_pkg::OP_BEQ, rs1[2:0], rs2[2:0], offset[21:0]));
  endfunction

  function void emit_bne(int rs1, int rs2, int offset);
    prog.push_back(gpu_pkg::encode_b_type(gpu_pkg::OP_BNE, rs1[2:0], rs2[2:0], offset[21:0]));
  endfunction

  function void emit_bar();
    prog.push_back(gpu_pkg::encode_ctrl(gpu_pkg::OP_BAR));
  endfunction

  function void emit_halt();
    prog.push_back(gpu_pkg::encode_ctrl(gpu_pkg::OP_HALT));
  endfunction

  function void emit_tid(int rd);
    prog.push_back(gpu_pkg::encode_i_type(gpu_pkg::OP_TID, rd[2:0], 3'b0, 22'b0));
  endfunction

  // ---- Send the program to driver ----
  task send_program();
    gpu_program_seq_item item = gpu_program_seq_item::type_id::create("prog_item");
    item.num_instructions = prog.size();
    item.instructions = new[prog.size()];
    foreach (prog[i])
      item.instructions[i] = prog[i];

    start_item(item);
    finish_item(item);

    `uvm_info("SEQ", $sformatf("Sent program with %0d instructions", prog.size()), UVM_MEDIUM)
    prog.delete();
  endtask

  // ---- Wait for DUT to halt ----
  task wait_for_halt(virtual gpu_obs_if obs_vif, int timeout_cycles = 50000);
    int count = 0;
    while (!obs_vif.core_halted && count < timeout_cycles) begin
      @(posedge obs_vif.mon_cb);
      count++;
    end
    if (count >= timeout_cycles)
      `uvm_error("SEQ", "Timeout waiting for core halt")
    else
      `uvm_info("SEQ", $sformatf("Core halted after %0d cycles", count), UVM_MEDIUM)
  endtask

endclass
