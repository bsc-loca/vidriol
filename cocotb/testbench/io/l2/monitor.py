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
# File       : monitor.py
# Author     : Nara Díaz
# Maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
# -----------------------------------------------------------------------------

from typing import Callable
from cocotb.triggers import ReadOnly, NextTimeStep, RisingEdge
from forastero import BaseMonitor

from .transaction import RefillRequest


class RefillMonitor(BaseMonitor):
    async def monitor(self, capture: Callable) -> None:
        while True:
            await RisingEdge(self.clk)

            # De-acknowledge the previous request
            self.io.set('frsp_noc_ack', 0)
            await ReadOnly()

            if self.io.get('freq_valid') == 0:
                continue

            request = RefillRequest(
                id=self.io.get('freq_id'),
                address=self.io.get('freq_paddr'),
                non_cacheable=self.io.get('freq_nc_req'),
            )
            self.log.info('Received refill request with id %d for 0x%x (nc=%d)', request.id, request.address, request.non_cacheable)
            capture(request)

            # acknowledge the request
            await NextTimeStep()
            self.io.set('frsp_noc_ack', 1)
