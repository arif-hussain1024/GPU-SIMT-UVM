//=============================================================================
// gpu_nested_divergence_seq.sv — Nested branches (stack depth > 1)
//=============================================================================
class gpu_nested_divergence_seq extends gpu_base_seq;
  `uvm_object_utils(gpu_nested_divergence_seq)

  function new(string name = "gpu_nested_divergence_seq");
    super.new(name);
  endfunction

  task body();
    // Nested divergence: first branch on tid[0], then branch on tid[1]
    //
    //  0: TID  R1           # R1 = tid
    //  1: ADDI R2, R0, 1    # R2 = 1
    //  2: AND  R3, R1, R2   # R3 = tid & 1 (bit 0)
    //  3: BNE  R3, R0, +6   # if (bit0 != 0), skip 5 instrs → PC 9
    //     -- even threads execute 4-8 --
    //  4: ADDI R2, R0, 2    # R2 = 2
    //  5: AND  R4, R1, R2   # R4 = tid & 2 (bit 1)
    //  6: BNE  R4, R0, +2   # if (bit1 != 0) skip 1 instr → PC 8
    //     -- threads with bit1=0 (tid=0,4) --
    //  7: ADDI R5, R0, 10   # R5 = 10 (only tid 0,4)
    //     -- reconverge inner --
    //  8: ADDI R6, R5, 20   # R6 = R5 + 20 (even threads)
    //     -- reconverge outer --
    //  9: ADD  R7, R5, R6   # R7 = R5 + R6 (all threads)
    // 10: HALT

    emit_tid(1);                // 0: R1 = tid
    emit_addi(2, 0, 1);        // 1: R2 = 1
    emit_and(3, 1, 2);         // 2: R3 = tid & 1 (bit 0)
    emit_bne(3, 0, 22'd6);     // 3: if odd, jump to PC 9
    emit_addi(2, 0, 2);        // 4: R2 = 2
    emit_and(4, 1, 2);         // 5: R4 = tid & 2 (bit 1)
    emit_bne(4, 0, 22'd2);     // 6: if bit1 set, jump to PC 8
    emit_addi(5, 0, 10);       // 7: R5 = 10 (only tid with bits [1:0] = 00)
    emit_addi(6, 5, 20);       // 8: R6 = R5 + 20 (even threads reconverge)
    emit_add(7, 5, 6);         // 9: R7 = R5 + R6 (all threads reconverge)
    emit_halt();                // 10: HALT

    send_program();
  endtask

endclass
