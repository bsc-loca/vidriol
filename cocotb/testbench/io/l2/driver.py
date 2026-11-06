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
# File       : driver.py
# Author     : Nara Díaz
# Maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
# -----------------------------------------------------------------------------

from cocotb.triggers import NextTimeStep, RisingEdge
from forastero import BaseDriver

from .transaction import L2ToVidriolTransaction, RefillResponse, InvalidationRequest


class L2ToVidriolDriver(BaseDriver):
    async def drive(self, obj: L2ToVidriolTransaction):
        await NextTimeStep()
        if obj.refill_response is not None:
            await self.drive_refill_response(obj.refill_response)
        if obj.invalidation_request is not None:
            await self.drive_invalidation_request(obj.invalidation_request)

    async def drive_refill_response(self, obj: RefillResponse):
        self.io.set('frsp_valid', 1)
        self.io.set('frsp_id', obj.id)
        self.io.set('frsp_data', obj.data)

        await RisingEdge(self.clk)
        self.log.info('Sent refill response for id %d with data 0x%x', obj.id, obj.data)

        self.io.set('frsp_valid', 0)

    async def drive_invalidation_request(self, obj: InvalidationRequest) -> None:
        self.io.set('frsp_valid', 1)
        self.io.set('frsp_inv_valid', 1)
        self.io.set('frsp_inv_paddr', obj.address)

        await RisingEdge(self.clk)
        self.log.info('Sent invalidation request for address 0x%x', obj.address)

        self.io.set('frsp_valid', 0)
        self.io.set('frsp_inv_valid', 0)
