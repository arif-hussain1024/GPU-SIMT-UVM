//=============================================================================
// gpu_arithmetic_seq.sv — ALU-only program (no memory, no divergence)
//=============================================================================
class gpu_arithmetic_seq extends gpu_base_seq;
  `uvm_object_utils(gpu_arithmetic_seq)

  function new(string name = "gpu_arithmetic_seq");
    super.new(name);
  endfunction

  task body();
    // R0 = 0 (always zero after reset)
    // R1 = thread_id
    emit_tid(1);            // R1 = tid (0-7)

    // R2 = R1 + 10
    emit_addi(2, 1, 10);    // R2 = tid + 10

    // R3 = R1 + R2
    emit_add(3, 1, 2);      // R3 = tid + (tid+10) = 2*tid + 10

    // R4 = R3 - R1
    emit_sub(4, 3, 1);      // R4 = (2*tid+10) - tid = tid + 10

    // R5 = R1 * R2
    emit_mul(5, 1, 2);      // R5 = tid * (tid+10)

    // R6 = R1 & R2
    emit_and(6, 1, 2);      // R6 = tid & (tid+10)

    // R7 = (R1 < R2) ? 1 : 0
    emit_slt(7, 1, 2);      // R7 = 1 (tid always < tid+10)

    // More ADDI
    emit_addi(0, 1, -1);    // R0 = tid - 1

    emit_halt();

    send_program();
  endtask

endclass
