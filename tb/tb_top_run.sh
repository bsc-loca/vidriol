#!/bin/bash
# -----------------------------------------------------------------------------
# Copyright (c) 2021-2026 Barcelona Supercomputing Center (BSC)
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
# Project    : Vidriol
# File       : tb_top_run.sh
# Author     : Neiel Leyva
# Maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
# -----------------------------------------------------------------------------

#use -batch as a flag to run in batch mode

INCLUDES=./../includes
RTL_DIR=./../rtl

CYCLES=-all
#VLOG_FLAGS="-svinputport=compat"
VLOG_FLAGS="-svinputport=compat +define+ICACHE_MONITOR"
#VLOG_FLAGS="+define+ICACHE_MONITOR"

rm -rf work

vlog $VLOG_FLAGS +acc=rn +incdir+ $INCLUDES/*.sv -F $RTL_DIR/*.f *.sv 

if [ -z "$1" ] 
then 
    vsim work.tb_top_icache -do "view wave" -do "run $CYCLES"
else
    vsim work.tb_top_icache $1 -do "run $CYCLES"
fi
