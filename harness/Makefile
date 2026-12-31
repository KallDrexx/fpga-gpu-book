# Top-level Makefile -- regression tests and shortcuts into projects/.
#
#   make test                    run every testbench in sim/ (and frame tests if present)
#   make test TESTS=tb_blinker   run a subset
#   make sim-tb_blinker          run one testbench and show its output
#   make wave-tb_blinker         run one with waveforms and open GTKWave
#   make frame                   run every frame test (sim/tb_frame_*.v)
#   make frame-patterns          run one frame test (from frame.mk)
#   make list                    list projects and testbenches
#
#   make build P=0.1-blink       build one project   (same as make -C projects/0.1-blink)
#   make prog  P=0.1-blink       build and program it
#   make report P=0.1-blink      show its resource report
#   make lint [P=0.1-blink]      lint one project, or all rtl/ modules and projects
#   make lint-rtl                lint every module in rtl/
#   make lint-blinker            lint one module in rtl/
#   make bundle P=0.1-blink      bundle its top module and dependencies into one .v file
#   make build-all               build every project (catches breakage in old steps)
#   make new   P=0.2-sim         start a new Go Board project from projects/_template
#   make clean                   delete all build output

include mk/sim.mk
-include frame.mk

# Run frame tests after unit tests unless TESTS=... selects a subset or no
# frame testbenches are present yet (sync_harness.sh copies frame.mk early).
ifneq ($(wildcard frame.mk),)
ifneq ($(wildcard sim/tb_frame_*.v),)
ifeq ($(origin TESTS),file)
test: frame
endif
endif
endif

PROJECTS := $(sort $(filter-out _%,$(patsubst projects/%/Makefile,%,$(wildcard projects/*/Makefile))))

.DEFAULT_GOAL := help
.PHONY: help list build prog report lint lint-rtl bundle build-all new clean check-p

help:
	@sed -n '2,21p' Makefile | sed 's/^# \{0,1\}//'

list:
	@echo "Projects:";    printf '  %s\n' $(PROJECTS)
	@echo "Testbenches:"; printf '  %s\n' $(ALL_TESTS)

check-p:
	@test -n "$(P)" || { echo "Set P=<project>, one of: $(PROJECTS)"; exit 1; }
	@test -f projects/$(P)/Makefile || { echo "No project projects/$(P)"; exit 1; }

build: check-p
	$(MAKE) -C projects/$(P)

prog report bundle: check-p
	$(MAKE) -C projects/$(P) $@

lint-rtl:
	@fail=0; \
	for f in $(RTL_SRCS); do \
	  mod=$$(basename "$$f" .v); \
	  echo "== rtl: $$mod =="; \
	  $(VERILATOR) $(VLINT_FLAGS) $(VLIB) --top-module "$$mod" "$$f" || fail=$$((fail + 1)); \
	done; \
	if [ $$fail -ne 0 ]; then \
	  echo "----"; echo "$$fail RTL module(s) failed lint"; exit 1; \
	fi

lint-%:
	@f="$(firstword $(filter %/$*.v,$(RTL_SRCS)))"; \
	test -n "$$f" || { echo "No RTL file for module '$*' under rtl/"; exit 1; }; \
	$(VERILATOR) $(VLINT_FLAGS) $(VLIB) --top-module $* "$$f"

lint:
ifneq ($(strip $(P)),)
	@test -f projects/$(P)/Makefile || { echo "No project projects/$(P)"; exit 1; }
	$(MAKE) -C projects/$(P) lint
else
	@fail=0; \
	$(MAKE) --no-print-directory lint-rtl || fail=1; \
	proj_fail=0; \
	for p in $(PROJECTS); do \
	  echo "== $$p =="; \
	  $(MAKE) --no-print-directory -C projects/$$p lint || proj_fail=$$((proj_fail + 1)); \
	done; \
	if [ $$proj_fail -ne 0 ]; then \
	  echo "----"; echo "$$proj_fail project(s) failed lint"; fail=1; \
	fi; \
	exit $$fail
endif

build-all:
	@set -e; for p in $(PROJECTS); do echo "== $$p =="; $(MAKE) --no-print-directory -C projects/$$p; done

new:
	@test -n "$(P)" || { echo "Usage: make new P=<step>-<name>"; exit 1; }
	@test ! -e projects/$(P) || { echo "projects/$(P) already exists"; exit 1; }
	cp -r projects/_template projects/$(P)
	sed -i 's/^PROJ  := .*/PROJ  := $(lastword $(subst -, ,$(P)))/' projects/$(P)/Makefile
	@echo "Created projects/$(P). Edit its Makefile (SRCS, TESTS) and top_goboard.v."

clean: clean-sim
	@for p in $(PROJECTS) _template; do $(MAKE) --no-print-directory -C projects/$$p clean; done
	rm -rf build

# Optional repo-local Makefile rules and variable overrides.
#
# To add custom targets or overrides in a synced harness without them being
# overwritten by sync_harness.sh, create `local.mk` in the repo root.
# Missing `local.mk` is ignored, and including it here keeps `help` as the
# default goal unless `local.mk` explicitly overrides `.DEFAULT_GOAL`.
#
# Variables already defined and available to rules in `local.mk`:
#   Paths/lists (harness/Makefile, mk/config.mk, mk/sim.mk, frame.mk):
#     ROOT, RTL_DIRS, RTL_SRCS, VLIB, SIM_BUILD, IVLIB,
#     PROJECTS, ALL_TESTS, TESTS, FRAME_TESTS (if frame.mk is present)
#   Tool/flag defaults (`?=` in mk/config.mk, mk/sim.mk, frame.mk; `=` for FRAME_IVERILOG):
#     YOSYS, NEXTPNR_ICE40, ICEPACK, ICEPROG,
#     IVERILOG, VVP, GTKWAVE, VERILATOR, VLINT_FLAGS,
#     IVFLAGS, SIMFLAGS, PYTHON, FRAME_IVERILOG
#   Per-testbench extra non-rtl sources (mk/sim.mk):
#     tb_<name>_SRCS
#
# Notes:
#   - Use `=` or `:=` (not `?=`) to override the `?=` defaults above, and
#     `export VAR` if you want sub-makes under projects/ to inherit it.
#   - Extend existing targets with prerequisite-only rules, e.g. `test: my-check`.
#   - Override/append variables with `+=`, e.g. `FRAME_TESTS += ...` or `VLINT_FLAGS += ...`.
-include local.mk
