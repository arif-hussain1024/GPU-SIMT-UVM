#==============================================================================
# Makefile — GPU SIMT Core UVM Simulation
#==============================================================================

# Tool selection: vcs | xrun | questa
TOOL ?= vcs

# Test name (UVM test class)
TEST ?= gpu_smoke_test

# Verbosity
VERB ?= UVM_MEDIUM

# Seed
SEED ?= random

# Extra plusargs
EXTRA ?=

# ==== VCS ====================================================================
VCS_FLAGS  = -full64 -sverilog -ntb_opts uvm-1.2 -timescale=1ns/1ps
VCS_FLAGS += -debug_access+all +warn=all
VCS_FLAGS += -f filelist.f
VCS_FLAGS += +UVM_TESTNAME=$(TEST)
VCS_FLAGS += +UVM_VERBOSITY=$(VERB)
VCS_FLAGS += +ntb_random_seed=$(SEED)
VCS_FLAGS += $(EXTRA)

# ==== Xcelium (xrun) ========================================================
XRUN_FLAGS  = -64bit -uvm -sv -access +rwc -timescale 1ns/1ps
XRUN_FLAGS += -f filelist.f
XRUN_FLAGS += +UVM_TESTNAME=$(TEST)
XRUN_FLAGS += +UVM_VERBOSITY=$(VERB)
XRUN_FLAGS += -svseed $(SEED)
XRUN_FLAGS += $(EXTRA)

# ==== Questa =================================================================
QUESTA_FLAGS  = -sv -timescale 1ns/1ps
QUESTA_FLAGS += -f filelist.f

#------------------------------------------------------------------------------
# Targets
#------------------------------------------------------------------------------
.PHONY: compile run clean all smoke coalesce diverge random regression help

all: run

# ---- VCS ----
ifeq ($(TOOL),vcs)
compile:
	vcs $(VCS_FLAGS) -o simv

run: compile
	./simv +UVM_TESTNAME=$(TEST) +UVM_VERBOSITY=$(VERB) $(EXTRA)
endif

# ---- Xcelium ----
ifeq ($(TOOL),xrun)
run:
	xrun $(XRUN_FLAGS)

compile: run
endif

# ---- Questa ----
ifeq ($(TOOL),questa)
compile:
	vlog $(QUESTA_FLAGS)

run: compile
	vsim -c -do "run -all; quit" gpu_tb_top +UVM_TESTNAME=$(TEST) +UVM_VERBOSITY=$(VERB) $(EXTRA)
endif

# ---- Named test targets ----
smoke:
	$(MAKE) run TEST=gpu_smoke_test

coalesce:
	$(MAKE) run TEST=gpu_coalescing_test

diverge:
	$(MAKE) run TEST=gpu_divergence_test

random:
	$(MAKE) run TEST=gpu_random_test SEED=random

# ---- Regression: run all tests ----
regression:
	@echo "=== Running regression ==="
	$(MAKE) run TEST=gpu_smoke_test      SEED=1
	$(MAKE) run TEST=gpu_coalescing_test SEED=2
	$(MAKE) run TEST=gpu_divergence_test SEED=3
	$(MAKE) run TEST=gpu_random_test     SEED=100
	$(MAKE) run TEST=gpu_random_test     SEED=200
	$(MAKE) run TEST=gpu_random_test     SEED=300
	@echo "=== Regression complete ==="

# ---- Cleanup ----
clean:
	rm -rf simv simv.daidir csrc *.log *.vpd *.vcd *.fsdb
	rm -rf xcelium.d INCA_libs xrun.* *.shm
	rm -rf work transcript vsim.wlf
	rm -rf DVEfiles urgReport .inter.vpd.uvm

# ---- Help ----
help:
	@echo "GPU SIMT Core UVM Simulation Makefile"
	@echo ""
	@echo "Usage:"
	@echo "  make run    TEST=<test_name>   # Run a specific test"
	@echo "  make smoke                     # Run smoke test"
	@echo "  make coalesce                  # Run coalescing test"
	@echo "  make diverge                   # Run divergence test"
	@echo "  make random                    # Run random test"
	@echo "  make regression                # Run all tests"
	@echo "  make clean                     # Clean build artifacts"
	@echo ""
	@echo "Options:"
	@echo "  TOOL=vcs|xrun|questa           # Select simulator (default: vcs)"
	@echo "  VERB=UVM_LOW|UVM_MEDIUM|...    # UVM verbosity"
	@echo "  SEED=<number>|random           # Random seed"
