#!/bin/bash
# Build and run tb_hpic_rand.sv (constrained-random HPIC unit test) with Verilator.
#   run_hpic_rand.sh [build]            build into $OBJ (default tb/build_hpic_rand)
#   run_hpic_rand.sh run <plusargs...>  run one seed
# The HPIC packages come from this checkout. riscv_pkg.sv comes from the Sargantana tile the HPIC is
# a submodule of (rtl/icache/icache_dos -> rtl/core/sargantana), as in Komodo and sargantana_tile.
#
# RISCV_PKG : path to riscv_pkg.sv (default: the one of the Sargantana tile)
# VERILATOR : verilator binary (default: verilator from PATH)
# EXTRA     : extra verilator arguments, e.g. EXTRA=+define+TWO_CYCLE_INV_ENABLE
set -e
HERE=$(cd "$(dirname "$0")/.." && pwd)
OBJ=${OBJ:-$HERE/tb/build_hpic_rand}
INC=$HERE/includes
RISCV_PKG=${RISCV_PKG:-$HERE/../../core/sargantana/includes/riscv_pkg.sv}
VERILATOR=${VERILATOR:-verilator}
if [ "${1:-build}" = build ]; then
  [ -f "$RISCV_PKG" ] || { echo "riscv_pkg.sv not found: $RISCV_PKG (set RISCV_PKG)"; exit 1; }
  $VERILATOR --binary --timing -j 8 -Wno-fatal -Werror-USERFATAL -Wno-lint -Wno-style --top-module tb_hpic_rand $EXTRA \
    +define+ICACHE_PKG_NAME=sargantana_hpic_pkg +define+SIMULATION +incdir+$INC \
    $RISCV_PKG \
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
