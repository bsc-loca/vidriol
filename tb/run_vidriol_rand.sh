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
# File                     : run_vidriol_rand.sh
# Main author & maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
# Original code            : Guillem López-Paradís
# -----------------------------------------------------------------------------

# Build and run tb_vidriol_rand.sv (constrained-random Vidriol unit test) with Verilator.
#   run_vidriol_rand.sh [build]            build into $OBJ (default tb/build_vidriol_rand)
#   run_vidriol_rand.sh run <plusargs...>  run one seed
# The Vidriol packages come from this checkout. riscv_pkg.sv comes from the Sargantana tile the Vidriol is
# a submodule of (rtl/icache/icache_dos -> rtl/core/sargantana), as in Komodo and sargantana_tile.
#
# RISCV_PKG : path to riscv_pkg.sv (default: the one of the Sargantana tile)
# VERILATOR : verilator binary (default: verilator from PATH)
# EXTRA     : extra verilator arguments, e.g. EXTRA=+define+TWO_CYCLE_INV_ENABLE
set -e
HERE=$(cd "$(dirname "$0")/.." && pwd)
OBJ=${OBJ:-$HERE/tb/build_vidriol_rand}
INC=$HERE/includes
RISCV_PKG=${RISCV_PKG:-$HERE/../../core/sargantana/includes/riscv_pkg.sv}
VERILATOR=${VERILATOR:-verilator}
if [ "${1:-build}" = build ]; then
  [ -f "$RISCV_PKG" ] || { echo "riscv_pkg.sv not found: $RISCV_PKG (set RISCV_PKG)"; exit 1; }
  $VERILATOR --binary --timing -j 8 -Wno-fatal -Werror-USERFATAL -Wno-lint -Wno-style --top-module tb_vidriol_rand $EXTRA \
    +define+ICACHE_PKG_NAME=sargantana_vidriol_pkg +define+SIMULATION +incdir+$INC \
    $RISCV_PKG \
    $INC/drac_icache_pkg.sv $INC/sargantana_vidriol_pkg.sv \
    $HERE/rtl/reg_ff_d.sv $HERE/rtl/reg_ff_sr.sv $HERE/rtl/vidriol_sram.sv $HERE/rtl/data_sram.sv \
    $HERE/rtl/tag_sram.sv $HERE/rtl/icache_tzc.sv $HERE/rtl/icache_tzc_idx.sv $HERE/rtl/icache_lfsr.sv \
    $HERE/rtl/icache_plru_unit.sv $HERE/rtl/icache_replace_unit.sv $HERE/rtl/icache_pb_replace_unit.sv \
    $HERE/rtl/icache_checker.sv $HERE/rtl/icache_ctrl.sv $HERE/rtl/nic_buffer.sv $HERE/rtl/prefetch_buffer.sv \
    $HERE/rtl/prefetch.sv $HERE/rtl/vidriol_icache_top.sv $HERE/tb/tb_vidriol_rand.sv \
    --Mdir $OBJ -o Vtb_vidriol_rand
else
  shift; exec $OBJ/Vtb_vidriol_rand "$@"
fi
