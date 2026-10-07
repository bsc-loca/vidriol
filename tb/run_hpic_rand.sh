#!/bin/bash
# Build and run tb_hpic_rand.sv (constrained-random HPIC unit test) with Verilator.
#   run_hpic_rand.sh [build]            build into $OBJ (default /tmp/hpic_rand)
#   run_hpic_rand.sh run <plusargs...>  run one seed
# Packages come from the Komodo tree (core/sargantana_tile/rtl/...), as in the Komodo build.
set -e
HERE=$(cd "$(dirname "$0")/.." && pwd)
KOMODO=${KOMODO:-$(cd "$HERE/../.." && pwd)}
OBJ=${OBJ:-/tmp/hpic_rand}
INC=$KOMODO/core/sargantana_tile/rtl/icache/icache_dos/includes
if [ "${1:-build}" = build ]; then
  verilator --binary --timing -j 8 -Wno-fatal -Wno-lint -Wno-style --top-module tb_hpic_rand \
    +define+ICACHE_PKG_NAME=sargantana_hpic_pkg +define+SIMULATION +incdir+$INC \
    $KOMODO/core/sargantana_tile/rtl/core/sargantana/includes/riscv_pkg.sv \
    $INC/drac_icache_pkg.sv $INC/sargantana_hpic_pkg.sv \
    $HERE/rtl/reg_ff_d.sv $HERE/rtl/reg_ff_sr.sv $HERE/rtl/hpic_sram.sv $HERE/rtl/data_sram.sv \
    $HERE/rtl/tag_sram.sv $HERE/rtl/icache_tzc.sv $HERE/rtl/icache_tzc_idx.sv $HERE/rtl/icache_lfsr.sv \
    $HERE/rtl/icache_plru_unit.sv $HERE/rtl/icache_replace_unit.sv $HERE/rtl/icache_pb_replace_unit.sv \
    $HERE/rtl/icache_checker.sv $HERE/rtl/icache_ctrl.sv $HERE/rtl/nic_buffer.sv $HERE/rtl/prefetch_buffer.sv \
    $HERE/rtl/prefetch.sv $HERE/rtl/top_icache_dos.sv $HERE/tb/tb_hpic_rand.sv \
    --Mdir $OBJ -o Vtb_hpic_rand
else
  shift; exec $OBJ/Vtb_hpic_rand "$@"
fi
