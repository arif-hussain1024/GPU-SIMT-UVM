//=============================================================================
// gpu_latency_hiding_seq.sv — Demonstrates warp-level latency hiding
//=============================================================================
class gpu_latency_hiding_seq extends gpu_base_seq;
  `uvm_object_utils(gpu_latency_hiding_seq)

  function new(string name = "gpu_latency_hiding_seq");
    super.new(name);
  endfunction

  task body();
    // Both warps issue global loads. While one is stalled waiting for memory,
    // the scheduler should switch to the other warp for ALU work.
    //
    //  0: TID  R1             # R1 = tid
    //  1: ADDI R2, R0, 4      # R2 = 4
    //  2: MUL  R3, R1, R2     # R3 = tid * 4
    //  3: ADDI R4, R0, 0x100  # R4 = base addr
    //  4: ADD  R3, R3, R4     # R3 = base + tid*4
    //  5: LDG  R5, R3, 0     # R5 = gmem[R3] — long latency!
    //     -- scheduler should switch to other warp while this one waits --
    //  6: ADDI R6, R5, 1      # R6 = loaded_value + 1
    //  7: ADD  R7, R6, R1     # R7 = R6 + tid
    //  8: ADDI R0, R7, 42     # R0 = R7 + 42 (more ALU to keep busy)
    //  9: HALT

    emit_tid(1);                // 0
    emit_addi(2, 0, 4);        // 1
    emit_mul(3, 1, 2);         // 2
    emit_addi(4, 0, 22'h100);  // 3
    emit_add(3, 3, 4);         // 4
    emit_ldg(5, 3, 0);         // 5: global load (long latency)
    emit_addi(6, 5, 1);        // 6
    emit_add(7, 6, 1);         // 7
    emit_addi(0, 7, 42);       // 8
    emit_halt();                // 9

    send_program();
  endtask

endclass
