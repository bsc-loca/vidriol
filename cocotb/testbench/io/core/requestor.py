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
# File       : requestor.py
# Author     : Nara Díaz
# Maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
# -----------------------------------------------------------------------------

from cocotb.triggers import ReadWrite, RisingEdge
from forastero import BaseDriver

from .transaction import CoreRequest


class CoreRequestor(BaseDriver):
    async def drive(self, obj: CoreRequest) -> None:
        await ReadWrite()

        while self.io.get('drsp_ready') != 1:
            self.log.debug('Cycle skipped waiting for ready signal')
            await RisingEdge(self.clk)
            await ReadWrite()

        self.io.set('dreq_valid', 1)
        self.io.set('dreq_xaddr', obj.address)
        self.tb.dut.trsp_ppn_i.value = obj.address >> 12  # TEMP hack

        await RisingEdge(self.clk)
        self.log.info('Sent fetch request for address 0x%x', obj.address)

        self.io.set('dreq_valid', 0)
