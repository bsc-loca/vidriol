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

from cocotb.triggers import ReadOnly, RisingEdge
from forastero import BaseMonitor

from .transaction import Replacement


class ReplacementSnoopyMonitor(BaseMonitor):
    async def monitor(self, capture: Callable) -> None:
        # Captures are delayed one cycle, so that an immediately evicted line
        # can be returned to the core before it is replaced
        delayed_captures = []

        while True:
            await RisingEdge(self.clk)
            await ReadOnly()

            for replacement in delayed_captures:
                capture(replacement)
            delayed_captures.clear()

            # FIXME: This is really dirty, we should not need to access _hier directly
            for i in range(len(self.io.valid._hier)):
                if int(self.io.valid._hier[i].value) == 0:
                    continue

                replacement = Replacement(
                    address=int(self.io.addr._hier[i].value),
                )
                self.log.info(
                    "Detected replacement of address 0x%x", replacement.address
                )
                delayed_captures.append(replacement)
