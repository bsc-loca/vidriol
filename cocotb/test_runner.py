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
# File       : test_runner.py
# Author     : Nara Díaz
# Maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
# -----------------------------------------------------------------------------

import cocotb_tools.runner
import multiprocessing
from pathlib import Path
from typing import Callable
import pytest

from bsc_pytest_cocotb.plugin import CocotbDUT, DUTRecipe

pytest_plugins = 'bsc_pytest_cocotb.plugin'

# Ensure cocotb uses all available CPU cores for parallel builds
cocotb_tools.runner.MAX_PARALLEL_BUILD_JOBS = multiprocessing.cpu_count()

class TestDutVidriol(CocotbDUT):
    tb_path = Path(__file__).resolve().parent

    @classmethod
    def recipe(cls) -> DUTRecipe:
        return DUTRecipe(
            hdl_toplevel='vidriol_wrapper',
            sources=[
                cls.tb_path / 'vidriol_replacement_snoopy.sv',
                cls.tb_path / 'vidriol_wrapper.sv',
            ],
            build_args=[
                '-F', str(cls.tb_path / 'filelist.f'),
                '--error-limit', '999',
                '-Wno-WIDTHEXPAND',
                '-Wno-UNOPTFLAT',
            ],
        )

    @pytest.mark.cocotb_test_module('testbench')
    def test(self, run_tb_test: Callable, monkeypatch: pytest.MonkeyPatch):
        with monkeypatch.context() as ctx:
            ctx.setenv('TEST_PARAMS', str(self.tb_path / 'params.json'))

            run_tb_test()

class TestDutVidriolTwoCycleInvalidation(TestDutVidriol):
    @classmethod
    def recipe(cls) -> DUTRecipe:
        recipe = super().recipe()
        recipe.defines['TWO_CYCLE_INV_ENABLE'] = True
        return recipe

