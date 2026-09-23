//=============================================================================
// gpu_coalesced_load_seq.sv — Fully coalesced global memory loads
//=============================================================================
class gpu_coalesced_load_seq extends gpu_base_seq;
  `uvm_object_utils(gpu_coalesced_load_seq)

  function new(string name = "gpu_coalesced_load_seq");
    super.new(name);
  endfunction

  task body();
    // Each thread loads from base + thread_id * 4 (sequential word addresses)
    // All 4 lanes in a warp access consecutive addresses → fully coalesced (1 txn)
    //
    // Base address = 0x1000
    // Thread 0: 0x1000, Thread 1: 0x1004, Thread 2: 0x1008, Thread 3: 0x100C
    // Thread 4: 0x1010, Thread 5: 0x1014, Thread 6: 0x1018, Thread 7: 0x101C

    // R1 = thread_id
    emit_tid(1);

    // R2 = thread_id * 4
    emit_addi(3, 0, 4);     // R3 = 4
    emit_mul(2, 1, 3);      // R2 = tid * 4

    // R3 = base address (0x1000)
    emit_addi(3, 0, 22'h1000);  // R3 = 0x1000

    // R4 = R3 + R2 = base + tid*4
    emit_add(4, 3, 2);      // R4 = effective address

    // R5 = GlobalMem[R4]
    emit_ldg(5, 4, 0);      // R5 = mem[R4 + 0]

    // R6 = R5 + 1
    emit_addi(6, 5, 1);     // R6 = loaded_data + 1

    emit_halt();

    send_program();
  endtask

endclass
