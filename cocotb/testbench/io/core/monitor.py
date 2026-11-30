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
from cocotb.triggers import NextTimeStep, ReadOnly, RisingEdge
from forastero import BaseMonitor

from .transaction import CoreResponse


class CoreMonitor(BaseMonitor):
    async def monitor(self, capture: Callable) -> None:
        while True:
            await RisingEdge(self.clk)
            await ReadOnly()

            if self.io.get('drsp_valid') == 0:
                continue

            response = CoreResponse(
                data=self.io.get('drsp_data'),
                address=self.io.get('drsp_xaddr'),
            )
            # FIXME: Capture is delayed to allow the refill to be processed first,
            #        this should be replaced with some sort of synchronization
            await NextTimeStep()
            self.log.info('Fetched 0x%x with data: 0x%x', response.address, response.data)
            capture(response)
