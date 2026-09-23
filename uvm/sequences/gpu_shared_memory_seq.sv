//=============================================================================
// gpu_shared_memory_seq.sv — Shared memory with bank conflict patterns
//=============================================================================
class gpu_shared_memory_seq extends gpu_base_seq;
  `uvm_object_utils(gpu_shared_memory_seq)

  function new(string name = "gpu_shared_memory_seq");
    super.new(name);
  endfunction

  task body();
    // Test 1: No bank conflicts — each lane writes to a different bank
    //   Lane 0 → addr 0  (bank 0)
    //   Lane 1 → addr 4  (bank 1)
    //   Lane 2 → addr 8  (bank 2)
    //   Lane 3 → addr 12 (bank 3)
    //
    // Test 2: Bank conflicts — all lanes access same bank
    //   Lane 0 → addr 0   (bank 0)
    //   Lane 1 → addr 16  (bank 0)
    //   Lane 2 → addr 32  (bank 0)
    //   Lane 3 → addr 48  (bank 0)

    // ---- Conflict-free writes ----
    emit_tid(1);                // R1 = tid

    // Compute lane_id within warp: R2 = tid % 4
    emit_addi(7, 0, 4);        // R7 = 4

    // R2 = lane_id * 4 (byte addr, each lane to different bank)
    emit_mul(2, 1, 7);         // R2 = tid * 4

    // R3 = value to store = tid + 0xAA
    emit_addi(3, 1, 22'hAA);   // R3 = tid + 0xAA

    // Store to shared memory (conflict-free)
    emit_sts(3, 2, 0);         // smem[R2] = R3

    // Read back from shared memory
    emit_lds(4, 2, 0);         // R4 = smem[R2]

    // ---- Bank-conflict writes ----
    // All lanes access bank 0: addr = lane_id * 16
    emit_addi(7, 0, 16);       // R7 = 16
    emit_mul(5, 1, 7);         // R5 = tid * 16 (all hit bank 0)

    // Store with conflicts
    emit_sts(3, 5, 0);         // smem[R5] = R3 (bank conflict!)

    // Read back with conflicts
    emit_lds(6, 5, 0);         // R6 = smem[R5] (bank conflict!)

    emit_halt();

    send_program();
  endtask

endclass
