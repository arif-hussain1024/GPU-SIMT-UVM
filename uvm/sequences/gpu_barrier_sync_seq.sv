//=============================================================================
// gpu_barrier_sync_seq.sv — Barrier synchronization for cross-warp sharing
//=============================================================================
class gpu_barrier_sync_seq extends gpu_base_seq;
  `uvm_object_utils(gpu_barrier_sync_seq)

  function new(string name = "gpu_barrier_sync_seq");
    super.new(name);
  endfunction

  task body();
    // Warp 0 writes data to shared memory, then barrier.
    // Warp 1 does some ALU work, hits barrier.
    // After barrier, warp 1 reads warp 0's data from shared memory.
    //
    // Both warps execute the SAME program but with different thread IDs:
    //   Warp 0: tid 0-3, warp 1: tid 4-7
    //
    // Program:
    //  0: TID  R1                # R1 = tid
    //  1: ADDI R2, R0, 4         # R2 = 4 (NUM_LANES)
    //  2: SLT  R3, R1, R2        # R3 = (tid < 4) ? 1 : 0 → warp 0 flag
    //  3: BEQ  R3, R0, +3        # if warp 1 (tid >= 4), skip writes → PC 6
    //     -- Warp 0 writes to smem --
    //  4: MUL  R4, R1, R2        # R4 = tid * 4 (byte addr)
    //  5: STS  R1, R4, 0         # smem[tid*4] = tid
    //     -- Reconverge --
    //  6: BAR                    # barrier: wait for all warps
    //     -- After barrier, warp 1 reads warp 0's data --
    //  7: BNE  R3, R0, +3        # if warp 0 (tid < 4), skip reads → PC 10
    //     -- Warp 1 reads from smem --
    //  8: ADDI R5, R1, -4        # R5 = tid - 4 (= lane_id in warp 1)
    //  9: MUL  R4, R5, R2        # R4 = (tid-4) * 4
    //     -- Reconverge --
    // 10: LDS  R6, R4, 0         # R6 = smem[R4] (warp 1 reads warp 0's data)
    // 11: HALT

    emit_tid(1);                   // 0
    emit_addi(2, 0, 4);           // 1: R2 = 4
    emit_slt(3, 1, 2);            // 2: R3 = (tid < 4)
    emit_beq(3, 0, 22'd3);        // 3: if warp1, skip to 6
    emit_mul(4, 1, 2);            // 4: R4 = tid * 4
    emit_sts(1, 4, 0);            // 5: smem[R4] = R1
    emit_bar();                    // 6: barrier
    emit_bne(3, 0, 22'd3);        // 7: if warp0, skip to 10
    emit_addi(5, 1, -4);          // 8: R5 = tid - 4
    emit_mul(4, 5, 2);            // 9: R4 = (tid-4)*4
    emit_lds(6, 4, 0);            // 10: R6 = smem[R4]
    emit_halt();                   // 11

    send_program();
  endtask

endclass
