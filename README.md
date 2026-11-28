## Author

**Arif Hussain**
| M.S. Electrical and Computer Engineering, University of Florida

# Simplified GPU SIMT Core with Memory Deduplication — UVM Verification

A parameterized GPU streaming multiprocessor (SM) core implementing SIMT execution, warp scheduling, thread divergence/reconvergence, memory coalescing, shared memory with bank conflicts, and barrier synchronization — fully verified with a UVM testbench.

## Architecture

| Parameter | Value | Description |
|-----------|-------|-------------|
| NUM_WARPS | 2 | Warps for latency hiding and barrier sync |
| NUM_LANES | 4 | Threads per warp (SIMT width) |
| DATA_WIDTH | 32 | Standard word width |
| NUM_REGS | 8 | Registers per thread (R0–R7) |
| SHARED_MEM_SIZE | 256 B | 64 words, 4 banks |
| COALESCE_LINE_SIZE | 16 B | 4 words per coalesced block |
| IMEM_DEPTH | 256 | Instruction memory entries |

**Total threads:** 2 warps × 4 lanes = 8 threads

### ISA (32-bit fixed-width, 16 instructions)

| Opcode | Mnemonic | Description |
|--------|----------|-------------|
| 0x0 | NOP | No operation |
| 0x1 | ADD | Rd = Rs1 + Rs2 |
| 0x2 | SUB | Rd = Rs1 − Rs2 |
| 0x3 | MUL | Rd = Rs1 × Rs2 (lower 32) |
| 0x4 | AND | Rd = Rs1 & Rs2 |
| 0x5 | SLT | Rd = (Rs1 < Rs2) ? 1 : 0 |
| 0x6 | ADDI | Rd = Rs1 + imm |
| 0x7 | LDG | Rd = GlobalMem[Rs1 + imm] |
| 0x8 | STG | GlobalMem[base + imm] = Rs |
| 0x9 | LDS | Rd = SharedMem[Rs1 + imm] |
| 0xA | STS | SharedMem[base + imm] = Rs |
| 0xB | BEQ | Divergent branch if equal |
| 0xC | BNE | Divergent branch if not equal |
| 0xD | BAR | Barrier synchronization |
| 0xE | HALT | Halt this warp |
| 0xF | TID | Rd = thread_id |

### Key GPU Concepts Demonstrated

- **SIMT execution** — Active mask controls per-lane participation; all lanes execute same instruction with own data
- **Warp scheduling + latency hiding** — Round-robin scheduler switches to ready warp during memory stalls
- **Thread divergence/reconvergence** — Stack-based NVIDIA-style divergence with mask management
- **Memory coalescing** — Coalescer groups per-lane addresses into minimal AXI4 transactions
- **Shared memory + bank conflicts** — 4-bank scratchpad with conflict serialization
- **Barrier synchronization** — Cross-warp sync primitive for data sharing

## RTL Module Hierarchy

```
gpu_core (top-level + master FSM)
├── instruction_memory
├── warp_scheduler (round-robin)
├── warp_state [×2] (PC, active mask, flags)
│   └── divergence_stack [×2]
├── instruction_decoder
├── register_file (banked: warps × lanes × regs)
├── alu [×4] (one per SIMT lane)
├── shared_memory (4 banks, conflict serialization)
├── memory_coalescer (groups addresses → min AXI txns)
└── axi_master_if (AXI4 master)
```

## UVM Verification Environment

```
gpu_test
└── gpu_env
    ├── gpu_program_agent      # Loads GPU programs into IMEM
    ├── axi_slave_agent        # AXI4 memory responder
    ├── gpu_scoreboard         # Behavioral golden reference model
    └── gpu_coverage           # 7 functional covergroups
```

### Constrained-Random Sequences

| Sequence | What it tests |
|----------|---------------|
| `gpu_arithmetic_seq` | ALU correctness across all lanes |
| `gpu_coalesced_load_seq` | Fully coalesced global loads (1 AXI txn) |
| `gpu_scattered_load_seq` | Fully scattered loads (4 AXI txns) |
| `gpu_partial_coalesce_seq` | Partial coalescing (2–3 txns) |
| `gpu_divergent_branch_seq` | Branch divergence and reconvergence |
| `gpu_nested_divergence_seq` | Nested branches (stack depth > 1) |
| `gpu_shared_memory_seq` | Shared memory with bank conflicts |
| `gpu_barrier_sync_seq` | Cross-warp barrier data sharing |
| `gpu_latency_hiding_seq` | Warp scheduling during memory stalls |
| `gpu_random_program_seq` | Fully constrained-random programs |

### Functional Coverage (7 Covergroups)

1. **Instruction mix** — All opcodes × both warps
2. **Divergence** — Active lane count, stack depth, direction
3. **Memory coalescing** — Coalesce count × load/store
4. **Shared memory bank conflicts** — Conflict count × load/store
5. **Warp scheduling** — Selected warp, ready count, transitions
6. **Barrier** — Arrival order, barrier count per program
7. **Memory ordering** — RAW hazards, cross-warp sharing

### SVA Assertions

- SIMT mask correctness (inactive lanes don't write)
- Register file write integrity (ALU result matches writeback)
- Bank conflict serialization (conflicts resolve without data loss)
- Barrier correctness (release only when all warps arrive)
- Divergence reconvergence (mask restored correctly)
- Warp scheduler fairness (no starvation)
- AXI protocol compliance (valid/ready stability)
- Coalescing bounds (count within [1, NUM_LANES])

## Running Simulations

```bash
cd sim/

# Smoke test (ALU only)
make smoke

# Coalescing tests
make coalesce

# Divergence / barrier / shared memory tests
make diverge

# Constrained-random test
make random

# Full regression
make regression

# Custom test with options
make run TEST=gpu_random_test SEED=42 VERB=UVM_HIGH

# Clean
make clean
```

### Supported Simulators

- **Synopsys VCS** (default): `make run TOOL=vcs`
- **Cadence Xcelium**: `make run TOOL=xrun`
- **Siemens Questa**: `make run TOOL=questa`

## File Structure

```
gpu-simt-uvm/
├── rtl/                    # Synthesizable RTL
│   ├── gpu_pkg.sv          # Parameters, types, enums
│   ├── gpu_core.sv         # Top + master FSM
│   ├── warp_scheduler.sv
│   ├── warp_state.sv
│   ├── divergence_stack.sv
│   ├── instruction_memory.sv
│   ├── instruction_decoder.sv
│   ├── register_file.sv
│   ├── alu.sv
│   ├── shared_memory.sv
│   ├── memory_coalescer.sv
│   └── axi_master_if.sv
├── tb/                     # Testbench
│   ├── gpu_tb_top.sv
│   ├── gpu_if.sv
│   └── gpu_assertions.sv
├── uvm/                    # UVM verification
│   ├── gpu_test_pkg.sv
│   ├── gpu_env.sv
│   ├── gpu_scoreboard.sv
│   ├── gpu_coverage.sv
│   ├── gpu_program_agent/
│   ├── axi_slave_agent/
│   ├── sequences/
│   └── tests/
├── sim/
│   ├── Makefile
│   └── filelist.f
└── README.md
```

## Tools & Languages

- **RTL:** SystemVerilog
- **Verification:** UVM 1.2, SystemVerilog Assertions (SVA)
- **Simulation:** VCS / Xcelium / Questa
