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
# File       : testbench.py
# Author     : Nara Díaz
# Maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
# -----------------------------------------------------------------------------

from .forastero_utils.model import require_model
from .forastero_utils.module import BaseModularBench, require_module

from .io.core.module import CoreModule
from .io.mmu.module import MmuModule
from .io.l2.module import L2Module
from .io.replacement_snoopy.module import ReplacementSnoopyModule

from .models.icache import ICacheModel
from .models.memory import RandomizedMemoryModel


@require_module(CoreModule)
@require_module(MmuModule)
@require_module(L2Module)
@require_module(ReplacementSnoopyModule)
class Testbench(BaseModularBench):
    def __init__(self, dut):
        super().__init__(
            dut,
            clk=dut.clk_i,
            rst=dut.rstn_i, rst_active_high=False,
        )


@require_model(RandomizedMemoryModel)
@require_model(ICacheModel)
class TestbenchWithModel(Testbench):
    pass
