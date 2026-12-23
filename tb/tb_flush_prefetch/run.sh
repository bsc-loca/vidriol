#!/bin/bash
set -e
TB_DIR=$(cd "$(dirname "$0")" && pwd)
VIDRIOL=$(cd "$TB_DIR/../.." && pwd)
RISCV_PKG=${RISCV_PKG:-$VIDRIOL/../../core/sargantana/includes/riscv_pkg.sv}
OBJ=${OBJ:-$TB_DIR/build}
VERILATOR=${VERILATOR:-verilator}

[ -f "$RISCV_PKG" ] || { echo "riscv_pkg.sv not found: $RISCV_PKG (set RISCV_PKG)"; exit 1; }

rm -rf "$OBJ"
$VERILATOR --binary --timing -j 4 -Wno-fatal -Werror-USERFATAL -Wno-lint -Wno-style -Wno-WIDTH \
  +define+ICACHE_PKG_NAME=sargantana_vidriol_pkg +define+SIMULATION +incdir+$VIDRIOL/includes \
  "$RISCV_PKG" \
  "$VIDRIOL/includes/drac_icache_pkg.sv" "$VIDRIOL/includes/sargantana_vidriol_pkg.sv" \
  $(grep -v '^//' "$VIDRIOL/filelist.f" | sed "s#^\./#$VIDRIOL/#") \
  "$TB_DIR/tb_flush_prefetch.sv" \
  --top-module tb_flush_prefetch --Mdir "$OBJ" -o Vtb_flush_prefetch

"$OBJ/Vtb_flush_prefetch"
