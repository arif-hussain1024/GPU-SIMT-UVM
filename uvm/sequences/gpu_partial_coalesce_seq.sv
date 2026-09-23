//=============================================================================
// gpu_partial_coalesce_seq.sv — Partially coalesced memory accesses
//=============================================================================
class gpu_partial_coalesce_seq extends gpu_base_seq;
  `uvm_object_utils(gpu_partial_coalesce_seq)

  function new(string name = "gpu_partial_coalesce_seq");
    super.new(name);
  endfunction

  task body();
    // Threads 0,1 access same 16-byte block; threads 2,3 each in different blocks
    // → 3 transactions (partial coalescing)
    //
    // Thread 0: 0x3000, Thread 1: 0x3004 (same block)
    // Thread 2: 0x3100              (different block)
    // Thread 3: 0x3200              (different block)
    // lane_id-based addressing within warp

    // R1 = thread_id
    emit_tid(1);

    // Compute lane_id = tid % 4
    emit_addi(7, 0, 22'd4);   // R7 = 4
    // R2 = tid (we'll use it directly for lane-based offset)

    // R3 = base
    emit_addi(3, 0, 22'h3000);

    // Lanes 0,1: offset = lane_id * 4 (within same block)
    // Lanes 2,3: offset = lane_id * 256 (scattered)
    // Use SLT to branch: if lane_id < 2, use small stride
    emit_addi(4, 0, 22'd2);   // R4 = 2
    emit_slt(5, 1, 4);        // R5 = (tid < 2) ? 1 : 0

    // Small stride: tid * 4
    emit_addi(6, 0, 22'd4);   // R6 = 4
    emit_mul(2, 1, 6);        // R2 = tid * 4

    // If R5 == 0 (tid >= 2), override with large stride
    emit_beq(5, 0, 22'd3);    // if (tid < 2 == 0) skip 2 instrs
    // Not-taken path (tid >= 2): R2 = tid * 256
    emit_addi(6, 0, 22'd256);
    emit_mul(2, 1, 6);
    // Reconvergence point:

    // R4 = base + offset
    emit_add(4, 3, 2);

    // Load
    emit_ldg(5, 4, 0);

    emit_halt();

    send_program();
  endtask

endclass
