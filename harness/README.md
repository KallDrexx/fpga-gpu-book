# Project harness

The Makefiles, simulation rules and starter files the book builds on. Copy this
directory out of the book repository to start your own project (see the root README).


## Layout

```
Makefile              regression tests + shortcuts into projects/
local.mk              (optional) your custom rules and overrides, never overwritten by sync_harness.sh
mk/
  config.mk           tool names (all overridable) and repo paths
  sim.mk              Icarus testbench rules: make test / sim-% / wave-%
  goboard.mk          iCE40 HX1K flow: yosys -> nextpnr-ice40 -> icepack -> iceprog
boards/goboard/       goboard.pcf, every Go Board pin
rtl/                  portable modules, one per file, file named after the module
  common/             blinker.v ...
sim/                  self-checking testbenches, sim/tb_<name>.v
projects/
  0.1-blink/          one directory per step: Makefile + thin top_goboard.v
  _template/          copied by `make new`
build/                all generated output (git-ignored)
```

Later phases add `mk/artyz7.mk` and `boards/artyz7/` for the openXC7 flow, and
Python golden models alongside the frame-dump harness in Step 1.2.

## Everyday commands

From the repo root:

| Command | What it does |
| --- | --- |
| `make test` | Runs every testbench in `sim/` (and `make frame` if frame testbenches are present), prints a PASS/FAIL summary, exits non-zero on any failure |
| `make test TESTS=tb_blinker` | Runs a subset |
| `make sim-tb_blinker` | Runs one testbench and shows its output (also writes a VCD) |
| `make wave-tb_blinker` | Runs one and opens the waveform in GTKWave |
| `make build P=0.1-blink` | Builds one project |
| `make prog P=0.1-blink` | Builds and programs the board |
| `make lint` / `make lint P=0.1-blink` | Runs Verilator lint on all `rtl/` modules and every project, or just one project |
| `make lint-rtl` / `make lint-blinker` | Runs Verilator lint on every module in `rtl/`, or just one module |
| `make bundle P=0.1-blink` | Combines a project's top module and dependencies into `projects/<P>/build/<proj>_bundle.v` |
| `make build-all` | Builds every project, to catch a change that breaks an old step |
| `make new P=0.2-sim` | Starts a new project from the template |
| `make list` / `make clean` | Lists projects and testbenches / deletes all build output |

Inside a project directory (e.g. `cd projects/0.1-blink`):

| Command | What it does |
| --- | --- |
| `make` | Synthesizes, places & routes, and packs `build/<proj>.bin` |
| `make prog` | Builds if needed and programs the board |
| `make clean prog` | Rebuilds from nothing and programs the board |
| `make report` | Prints resource use (LUTs, RAM, IO) and timing from the last build |
| `make lint` | Runs Verilator lint on the design (`SRCS`) |
| `make bundle` | Combines `SRCS` into a single self-contained `build/<proj>_bundle.v` |
| `make test` | Runs only this project's `TESTS` |
| `make clean` | Deletes this project's `build/` directory |

Tool names can be overridden, e.g. `make prog ICEPROG="openFPGALoader -b ice40_generic"`
or `make YOSYS=yowasp-yosys NEXTPNR_ICE40=yowasp-nextpnr-ice40 ICEPACK=yowasp-icepack`.

## Creating a new project

1. **Create the project directory**: from the repo root, run `make new` with a
   `<step>-<name>` identifier:
   ```sh
   make new P=0.2-sim
   ```
   This copies `projects/_template/` into `projects/<step>-<name>/` and updates
   `PROJ` in its `Makefile`.
2. **Update `projects/<step>-<name>/Makefile`**:
   - **`SRCS`**: list `top_goboard.v` and every portable Verilog module from
     `rtl/` that your design uses, via `$(ROOT)/rtl/...` paths. Synthesis and
     linting (`make lint`) only read files listed in `SRCS`:
     ```makefile
     SRCS  := top_goboard.v \
              $(ROOT)/rtl/common/blinker.v
     ```
   - **`TESTS`**: list the testbenches (names of `sim/tb_<name>.v` files
     without `.v`) that this step adds or depends on, separated by spaces.
     Adding a testbench to `TESTS` in the project's `Makefile` is required for
     `make test` to pick it up when run from within the project directory (if
     `TESTS` is left empty, `make test` inside the project directory will not
     run any tests, even though `make test` from the repo root automatically
     runs all `sim/tb_*.v` files):
     ```makefile
     TESTS := tb_blinker
     ```
3. **Edit `projects/<step>-<name>/top_goboard.v`** to connect Go Board pins
   (matching `boards/goboard/goboard.pcf`) to your modules in `rtl/`.
4. **Build and verify**: run `make test`, `make lint`, and `make` inside the
   project directory (or `make build P=<step>-<name>` from the repo root).

## Syncing updates and chapter testbenches

From the root of your project repository, run `./sync_harness.sh <source_dir>`
(pointing `<source_dir>` at your local `fpga-gpu-book` checkout) to update
harness files while preserving your custom `rtl/`, `projects/`, `sim/`, `.git/`,
`build/`, and optional `local.mk` files (only `projects/_template/` is synced
under `projects/`).

To pull in a specific chapter's `tb_*.v` testbench files into `sim/`, pass
`--chapter` (`-c`):

```sh
./sync_harness.sh /path/to/fpga-gpu-book --chapter 0.3
```

Other common uses:

- **Sync harness files only**: `./sync_harness.sh /path/to/fpga-gpu-book`
- **Preview without modifying files**: add `--dry-run` (`-n`), e.g.
  `./sync_harness.sh /path/to/fpga-gpu-book --chapter 0.3 --dry-run`

After copying a chapter's testbenches into `sim/`, remember to add their
`tb_<name>` entries to `TESTS` in your project's `Makefile` if you want
`make test` inside that project directory to run them.

## Conventions

- **Testbenches** are `sim/tb_<name>.v` with top module `tb_<name>`. Each prints exactly
  one line starting with `PASS` or `FAIL` and then calls `$finish`. A missing PASS line,
  any FAIL line, or a timeout counts as failure. Include a watchdog so a hang still FAILs.
- **No source lists for tests.** iverilog searches `rtl/` and its subdirectories
  (`-y`), so a module is found as long as its file is named after it.
- **Waveforms** are dumped only with `+vcd`, keeping `make test` fast.
- **Board code stays thin.** `top_goboard.v` maps pins to portable modules and holds
  nothing else, so Phase 3 can reuse every core under `top_artyz7.v`.
- **Read the report** after every build (`make report`); it prints LUT, RAM and IO use
  and the max clock frequency.
- **Commit each step with its testbench**, and run `make test` before committing.

## Step 0.1 checklist

1. Install OSS CAD Suite and put its `bin/` on `PATH`; `pip install -r requirements.txt`.
2. `make test` prints `1 passed, 0 failed`.
3. `cd projects/0.1-blink && make clean prog` rebuilds from nothing and programs the board.
4. LED 1 blinks 60 times in 60 seconds on a stopwatch; switches 1-4 light LEDs 1-4.
