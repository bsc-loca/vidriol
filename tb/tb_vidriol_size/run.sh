#!/bin/bash
# -----------------------------------------------------------------------------
# Copyright (c) 2026 Barcelona Supercomputing Center (BSC)
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
#
# Licensed under the Solderpad Hardware License v 2.1 (the "License"); you may
# not use this file except in compliance with the License, or, at your option,
# the Apache License version 2.0. You may obtain a copy of the License at
# https://solderpad.org/licenses/SHL-2.1/
#
# Unless required by applicable law or agreed to in writing, any work
# distributed under the License is distributed on an "AS IS" BASIS, WITHOUT
# WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied. See the
# License for the specific language governing permissions and limitations
# under the License.
# -----------------------------------------------------------------------------
# Project                  : Vidriol
# File                     : run.sh
# Main author & maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
# -----------------------------------------------------------------------------

# Build and run tb_vidriol_size with Verilator (>= 5.014) for several cache configurations.
# Run it from any directory, inside the container with verilator loaded.
#
#   ./run.sh                      # default sweep
#   CFGS="32:4 64:8" ./run.sh     # <CACHE_SIZE_KB>:<ASSOCIATIVITY> list
#   EXTRA=+define+TWO_CYCLE_INV_ENABLE ./run.sh
#
# RISCV_PKG : path to riscv_pkg.sv (default: the one of the Sargantana tile)
# JOBS      : verilator build jobs (default 2)

TB_DIR=$(cd "$(dirname "$0")" && pwd)
VIDRIOL=$(cd "$TB_DIR/../.." && pwd)
RISCV_PKG=${RISCV_PKG:-$VIDRIOL/../../core/sargantana/includes/riscv_pkg.sv}
CFGS=${CFGS:-"16:4 8:4 4:4 32:4 16:2 64:4 32:8"}
JOBS=${JOBS:-2}
RC=0

[ -f "$RISCV_PKG" ] || { echo "riscv_pkg.sv not found: $RISCV_PKG (set RISCV_PKG)"; exit 1; }

for c in $CFGS; do
  CS=${c%:*}; AS=${c#*:}; B=$TB_DIR/build_${CS}_${AS}
  rm -rf "$B"; mkdir -p "$B"
  # The instance package must match the instance, as the user is expected to do
  sed -e "s/CACHE_SIZE_KB *= *[0-9]*/CACHE_SIZE_KB   = $CS/" \
      -e "s/ASSOCIATIVITY *= *[0-9]* *;/ASSOCIATIVITY   = $AS ;/" \
      "$VIDRIOL/includes/sargantana_vidriol_pkg.sv" > "$B/sargantana_vidriol_pkg.sv"
  verilator --binary --timing -Wno-fatal -Werror-USERFATAL -Wno-lint -Wno-style -Wno-WIDTH $EXTRA \
    +define+ICACHE_PKG_NAME=sargantana_vidriol_pkg \
    "$RISCV_PKG" "$VIDRIOL/includes/drac_icache_pkg.sv" "$B/sargantana_vidriol_pkg.sv" \
    $(grep -v '^//' "$VIDRIOL/filelist.f" | sed "s#^\./#$VIDRIOL/#") "$TB_DIR/tb_vidriol_size.sv" \
    --top-module tb_vidriol_size -GCS=$CS -GAS=$AS --Mdir "$B/obj" -o Vtb -j $JOBS > "$B/build.log" 2>&1 \
    || { echo "BUILD FAIL $c (see $B/build.log)"; RC=1; continue; }
  "$B/obj/Vtb" 2>&1 | grep -v "^- " | tee "$B/sim.log"
  [ ${PIPESTATUS[0]} -eq 0 ] || RC=1
done
exit $RC
