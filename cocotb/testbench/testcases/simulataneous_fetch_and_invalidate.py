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
# File       : simulataneous_fetch_and_invalidate.py
# Author     : Nara Díaz
# Maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
# -----------------------------------------------------------------------------

from logging import Logger

from forastero import MonitorEvent
from forastero.bench import ClockCycles

from ..testbench import TestbenchWithModel
from ..io.core.transaction import CoreRequest
from ..io.l2.transaction import L2ToVidriolTransaction, InvalidationRequest


@TestbenchWithModel.testcase()
async def simultaneous_fetch_and_invalidate(
    tb: TestbenchWithModel,
    log: Logger,
):
    tb.dut.trsp_pma_i.value = 1  # Temp: hardcode TLB response to cacheable

    # Fill the cache entry
    tb.core_requestor.enqueue(CoreRequest(address=0x1000))
    await tb.core_monitor.wait_for(MonitorEvent.CAPTURE)
    await ClockCycles(tb.clk, 10)

    # Fetch and invalidate at the same time
    tb.core_requestor.enqueue(CoreRequest(address=0x1000))
    tb.l2_to_vidriol_driver.enqueue(L2ToVidriolTransaction(invalidation_request=InvalidationRequest(address=0x1000)))


@TestbenchWithModel.testcase()
async def invalidate_mid_refill(
    tb: TestbenchWithModel,
    log: Logger,
):
    tb.dut.trsp_pma_i.value = 1  # Temp: hardcode TLB response to cacheable

    # Start fetch and wait for the refill to start
    tb.core_requestor.enqueue(CoreRequest(address=0x1000))
    await tb.refill_monitor.wait_for(MonitorEvent.CAPTURE)

    # Send the invalidation
    tb.l2_to_vidriol_driver.enqueue(L2ToVidriolTransaction(invalidation_request=InvalidationRequest(address=0x1000)))