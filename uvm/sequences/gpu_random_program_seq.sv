//=============================================================================
// gpu_random_program_seq.sv — Constrained-random program generator
//=============================================================================
class gpu_random_program_seq extends gpu_base_seq;
  `uvm_object_utils(gpu_random_program_seq)

  // Knobs
  rand int unsigned program_length;
  rand int unsigned num_branches;
  rand int unsigned num_memory_ops;
  rand bit          use_barrier;
  rand bit          use_shared_mem;
  rand bit          use_global_mem;

  constraint c_length {
    program_length inside {[8:64]};
  }

  constraint c_branches {
    num_branches inside {[0:4]};
    num_branches < program_length / 4;
  }

  constraint c_memory {
    num_memory_ops inside {[0:8]};
    num_memory_ops < program_length / 3;
  }

  function new(string name = "gpu_random_program_seq");
    super.new(name);
  endfunction

  task body();
    int branch_targets[$];
    int pc;

    // Start with TID so threads have unique identities
    emit_tid(1);                        // R1 = tid
    emit_addi(2, 0, 4);                // R2 = 4 (useful constant)
    emit_mul(3, 1, 2);                 // R3 = tid * 4 (byte offset)
    emit_addi(4, 0, 22'h1000);         // R4 = global base address

    pc = 4;

    // Generate random body
    for (int i = 0; i < program_length - 6; i++) begin
      automatic int op_class;
      op_class = $urandom_range(0, 9);

      case (op_class)
        // ALU ops (60% probability)
        0, 1, 2, 3, 4, 5: begin
          automatic int alu_type = $urandom_range(0, 5);
          automatic int rd  = $urandom_range(5, 7);
          automatic int rs1 = $urandom_range(1, 7);
          automatic int rs2 = $urandom_range(1, 7);
          case (alu_type)
            0: emit_add(rd, rs1, rs2);
            1: emit_sub(rd, rs1, rs2);
            2: emit_mul(rd, rs1, rs2);
            3: emit_and(rd, rs1, rs2);
            4: emit_slt(rd, rs1, rs2);
            5: emit_addi(rd, rs1, $urandom_range(0, 100));
          endcase
        end

        // Branch (10%)
        6: begin
          if (num_branches > 0 && i + 4 < program_length - 6) begin
            automatic int offset = $urandom_range(2, 4);
            automatic int rs1 = $urandom_range(1, 3);
            if ($urandom_range(0, 1))
              emit_beq(rs1, 0, offset);
            else
              emit_bne(rs1, 0, offset);
            // Fill the skip body with NOPs (safe)
            for (int j = 0; j < offset - 1 && i + j + 1 < program_length - 6; j++) begin
              emit_addi($urandom_range(5, 7), $urandom_range(1, 4), $urandom_range(1, 50));
              i++;
              pc++;
            end
            num_branches--;
          end else begin
            emit_nop();
          end
        end

        // Global memory (15%)
        7, 8: begin
          if (use_global_mem && num_memory_ops > 0) begin
            automatic int rd = $urandom_range(5, 7);
            if ($urandom_range(0, 1)) begin
              emit_ldg(rd, 4, $urandom_range(0, 15) * 4);  // load from base+offset
            end else begin
              emit_stg(rd, 4, $urandom_range(0, 15) * 4);  // store to base+offset
            end
            num_memory_ops--;
          end else begin
            emit_addi($urandom_range(5, 7), $urandom_range(1, 4), $urandom_range(1, 20));
          end
        end

        // Shared memory (10%)
        9: begin
          if (use_shared_mem) begin
            automatic int rd = $urandom_range(5, 7);
            if ($urandom_range(0, 1)) begin
              emit_lds(rd, 3, 0);  // load from smem[tid*4]
            end else begin
              emit_sts(rd, 3, 0);  // store to smem[tid*4]
            end
          end else begin
            emit_nop();
          end
        end
      endcase

      pc++;
    end

    // Optional barrier before halt
    if (use_barrier) begin
      emit_bar();
      pc++;
    end

    // Always end with HALT
    emit_halt();

    send_program();
  endtask

endclass
