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
# File       : module.py
# Author     : Nara Díaz
# Maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
# -----------------------------------------------------------------------------

from forastero import BaseBench
from ...forastero_utils.module import BaseBenchModule

from .io import CoreIO
from .requestor import CoreRequestor
from .monitor import CoreMonitor


class CoreModule(BaseBenchModule):

    def on_init(self, target: BaseBench):
        io = CoreIO(target.dut, None)

        target.register(
            'core_requestor',
            CoreRequestor(target, io, target.clk, target.rst)
        )

        target.register(
            'core_monitor',
            CoreMonitor(target, io, target.clk, target.rst)
        )
