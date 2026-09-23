//=============================================================================
// gpu_scattered_load_seq.sv — Maximally uncoalesced global loads
//=============================================================================
class gpu_scattered_load_seq extends gpu_base_seq;
  `uvm_object_utils(gpu_scattered_load_seq)

  function new(string name = "gpu_scattered_load_seq");
    super.new(name);
  endfunction

  task body();
    // Each thread loads from widely separated addresses (stride = 256 bytes)
    // Thread 0: 0x2000, Thread 1: 0x2100, Thread 2: 0x2200, Thread 3: 0x2300
    // Each in a different 16-byte block → 4 separate AXI transactions per warp

    // R1 = thread_id
    emit_tid(1);

    // R2 = tid * 256 (large stride to separate blocks)
    emit_addi(3, 0, 22'd256);  // R3 = 256
    emit_mul(2, 1, 3);         // R2 = tid * 256

    // R3 = base address 0x2000
    emit_addi(3, 0, 22'h2000); // R3 = 0x2000

    // R4 = base + tid*256
    emit_add(4, 3, 2);         // R4 = scattered address

    // R5 = GlobalMem[R4]
    emit_ldg(5, 4, 0);

    // Store result back to different scattered location
    emit_addi(6, 4, 22'h1000); // R6 = R4 + 0x1000
    emit_stg(5, 6, 0);         // mem[R6] = R5

    emit_halt();

    send_program();
  endtask

endclass
