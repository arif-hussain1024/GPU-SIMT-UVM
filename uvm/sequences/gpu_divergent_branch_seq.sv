//=============================================================================
// gpu_divergent_branch_seq.sv — Thread divergence and reconvergence
//=============================================================================
class gpu_divergent_branch_seq extends gpu_base_seq;
  `uvm_object_utils(gpu_divergent_branch_seq)

  function new(string name = "gpu_divergent_branch_seq");
    super.new(name);
  endfunction

  task body();
    // Program: threads with even tid do extra work, odd ones skip
    //
    //  0: TID  R1         # R1 = thread_id
    //  1: ADDI R2, R0, 1  # R2 = 1
    //  2: AND  R3, R1, R2 # R3 = tid & 1 (0 for even, 1 for odd)
    //  3: BEQ  R3, R0, +3 # if (tid is even) skip 2 instructions
    //  4: ADDI R4, R1, 100  # odd-only: R4 = tid + 100
    //  5: ADDI R5, R1, 200  # odd-only: R5 = tid + 200
    //  6: ADD  R6, R4, R5   # reconverge: R6 = R4 + R5 (all lanes)
    //  7: ADDI R7, R6, 1    # R7 = R6 + 1 (all lanes)
    //  8: HALT

    emit_tid(1);                // 0: R1 = tid
    emit_addi(2, 0, 1);        // 1: R2 = 1
    emit_and(3, 1, 2);         // 2: R3 = tid & 1
    emit_beq(3, 0, 22'd3);     // 3: if even, branch to PC+3 (=6)
    emit_addi(4, 1, 100);      // 4: (odd) R4 = tid + 100
    emit_addi(5, 1, 200);      // 5: (odd) R5 = tid + 200
    emit_add(6, 4, 5);         // 6: reconverge: R6 = R4 + R5
    emit_addi(7, 6, 1);        // 7: R7 = R6 + 1
    emit_halt();                // 8: HALT

    send_program();
  endtask

endclass
