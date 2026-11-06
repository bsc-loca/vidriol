# -----------------------------------------------------------------------------
# Copyright (c) 2025-2026 Barcelona Supercomputing Center (BSC)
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
# File       : random.py
# Author     : Nara Díaz
# Maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
# -----------------------------------------------------------------------------

from logging import Logger

from ..testbench import TestbenchWithModel
from ..io.core.sequence import random_fetch_sequence
from ..io.l2.sequence import random_invalidation_sequence


#async def tlb_process():
#    while True:
#        await Timer(random.randint(10, 30), units="ns")
#        addr = random.randint(0, 0xFFFFF)
#        dut.fetch_addr.value = addr
#        dut.fetch_valid.value = 1
#        await RisingEdge(dut.clk_i)
#        dut.fetch_valid.value = 0
#        if dut.tlb_miss.value:
#            assert dut.stall.value == 1, "TLB miss should cause a stall"
#            await Timer(50, units="ns")  # Simulate TLB resolution
#            dut.tlb_ready.value = 1


@TestbenchWithModel.testcase(timeout=None)
@TestbenchWithModel.parameter('num_fetches', int)
async def icache_randomised_test(tb: TestbenchWithModel, log: Logger, num_fetches: int):
    tb.dut.trsp_pma_i.value = 1  # Temp: hardcode TLB response to cacheable

    # Start concurrent tasks
    #cocotb.start_soon(tlb_process())

    tb.schedule(
        random_fetch_sequence(
            core_requestor=tb.core_requestor,
            repetitions=num_fetches,
        ),
    )
    tb.schedule(
        random_invalidation_sequence(
            l2_to_vidriol_driver=tb.l2_to_vidriol_driver,
            repetitions=num_fetches,
        ),
        blocking=False,  # Don't care about invalidations after last fetch
    )
