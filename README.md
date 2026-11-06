Vidriol
================================

Vidriol is a parametrizable, non-blocking L1 instruction cache for 64-bit RISC-V
cores, written in SystemVerilog. It was developed at the Barcelona
Supercomputing Center (BSC) and is the instruction cache of the
Sargantana core tile.

Features
--------------------------------

- Configurable size, associativity and fetch width (16 KB, 4 ways and 16-byte
  fetches by default for Sargantana; 64-byte lines).
- Virtually indexed, physically tagged (Sv39): the sets are read in parallel
  with the ITLB lookup and the tag is the translated PPN.
- 4-stage pipeline with a 2-cycle hit latency.
- Non-blocking: up to 16 requests in flight to the L2, tracked by id.
- Next-line prefetcher with a dedicated prefetch buffer. The prefetch degree
  can be changed at run time through a CSR input (0 disables it).
- Pseudo-LRU replacement (or LFSR-based random replacement with
  `ICACHE_RAND_REP`).
- Non-cacheable fetches, selected by the PMA attribute of the translation.
- Coherence invalidations from the memory hierarchy, in one cycle (clears the
  whole set) or in two cycles with `TWO_CYCLE_INV_ENABLE` (tag compare, only the
  matching way is cleared).
- Flush (invalidate all lines) and kill (drop the request in flight) from the
  core.

How it works
--------------------------------

1. **Stage 1:** the core sends a virtual address (`dreq_i`). The index bits
   address the tag and data SRAMs of every way while the ITLB translates the
   page (`treq_o`/`tresp_i`).
2. **Stage 2:** the PPN is compared against the tags of the set. On a hit, the
   requested fetch block is returned to the core (`dresp_o`). Non-cacheable
   addresses and translation exceptions are detected here.
3. **Stage 3:** on a miss, the prefetch buffer is checked first. If the line is
   not there nor already requested, a fill request is sent to the L2
   (`freq_o`), and the prefetcher issues requests for the next lines up to the
   configured degree.
4. **Stage 4:** the L2 response (`fresp_i`) refills the line chosen by the
   replacement policy (prefetched lines go to the prefetch buffer) and the
   pending request is replayed and answered.

Invalidations arrive on the same L2 response channel and stall the pipeline
while the affected set is updated.

Repository layout
--------------------------------

| Path | Contents |
|---|---|
| `rtl/` | RTL. The top module is `vidriol_icache_top` (`rtl/vidriol_icache_top.sv`). |
| `includes/` | `drac_icache_pkg.sv` (common types) and the instance configuration packages. |
| `filelist.f` | RTL file list. |
| `cocotb/` | Randomised cocotb/pytest testbench (see `cocotb/README.md`). |
| `tb/` | Verilator testbenches: random fetch test, multi-size configuration test and unit tests. |
| `scripts/` | Lint waivers. |

Configuration and integration
--------------------------------

The cache is configured through an instance package, selected by the
`ICACHE_PKG_NAME` macro:

- `includes/instance_icache_pkg.sv`: generic template; edit its *user
  configuration* section (size, associativity, fetch size, prefetch degree,
  in-flight requests, address widths).
- `includes/sargantana_vidriol_pkg.sv`: the configuration used in Sargantana
  (needs Sargantana's `riscv_pkg`).

To instantiate it, compile `includes/drac_icache_pkg.sv`, one instance package
and the files in `filelist.f`. For several instances with different
configurations, copy the package under a new name. The configuration is
checked at elaboration time (for example, ways larger than a page).

Running the tests
--------------------------------

- **cocotb:** `cd cocotb && uv sync && uv run pytest` (or `nix develop`; see
  `cocotb/README.md`).
- **Verilator random test:** `tb/run_vidriol_rand.sh` (set `RISCV_PKG` to the
  Sargantana `riscv_pkg.sv`).
- **Size sweep:** `tb/tb_vidriol_size/run.sh` builds and runs several
  size/associativity configurations.

License
--------------------------------

Copyright (c) 2021-2026 Barcelona Supercomputing Center (BSC).

Vidriol is released under the Solderpad Hardware License v2.1
(`SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1`). At your option, you may
instead use it under the Apache License 2.0. See [LICENSE](LICENSE) for the
full text.

Maintainer: Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
