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
# File       : sequence.py
# Author     : Nara Díaz
# Maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
# -----------------------------------------------------------------------------

from cocotb.triggers import ClockCycles
import forastero
from forastero import DriverEvent, SeqContext, SeqProxy

from .transaction import InvalidationRequest, L2ToVidriolTransaction
from .driver import L2ToVidriolDriver


@forastero.sequence()
@forastero.requires('l2_to_vidriol_driver', L2ToVidriolDriver)
async def random_invalidation_sequence(
    ctx: SeqContext,
    l2_to_vidriol_driver: SeqProxy[L2ToVidriolDriver],
    repetitions: int = 10,
):
    for _ in range(repetitions):
        # Wait random amount of time between requests
        await ClockCycles(ctx.clk, ctx.random.randint(15, 50))

        # Generate a new request
        addr = ctx.random.randint(0, 0xFFFFF) & (~0x3f)  # Align to 64B
        request = InvalidationRequest(address=addr)
        async with ctx.lock(l2_to_vidriol_driver):
            await l2_to_vidriol_driver.enqueue(
                L2ToVidriolTransaction(invalidation_request=request),
                wait_for=DriverEvent.POST_DRIVE,
            ).wait()
