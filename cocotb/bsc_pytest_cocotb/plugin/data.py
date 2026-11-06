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
# File       : data.py
# Author     : Nara Díaz
# Maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
# -----------------------------------------------------------------------------

from abc import ABC, abstractmethod
from dataclasses import dataclass, field
from pathlib import Path
import warnings

with warnings.catch_warnings():
    warnings.filterwarnings('ignore', 'Python runners .* experimental')
    from cocotb_tools.runner import Runner


@dataclass(frozen=True)
class DUTRecipe:
    hdl_toplevel: str
    sources: list[Path]
    build_args: list[str]
    defines: dict[str, object] = field(default_factory=dict)

    def build(
        self,
        runner: Runner,
        waves: bool,
        build_dir: Path,
    ):
        extra_build_args = ['--trace-structs', '--trace-fst'] if waves else []

        runner.build(
            hdl_toplevel=self.hdl_toplevel,
            sources=self.sources,
            defines=self.defines,
            build_args=self.build_args + extra_build_args,
            waves=waves,
            build_dir=build_dir,
        )

    def __hash__(self):
        return hash((
            self.hdl_toplevel,
            tuple(self.sources),
            tuple(self.build_args),
            self.defines.items()
        ))


@dataclass(frozen=True)
class DUT:
    runner: Runner
    recipe: DUTRecipe
    waves: bool
    build_dir: Path

    def __post_init__(self):
        self.recipe.build(
            runner=self.runner,
            waves=self.waves,
            build_dir=self.build_dir,
        )


@dataclass(frozen=True)
class Testbench:
    dut: DUT
    test_module: str


@dataclass(frozen=True)
class TestbenchTest:
    testbench: Testbench
    test_name: str

    def run(self, test_dir: Path):
        self.testbench.dut.runner.test(
            build_dir=self.testbench.dut.build_dir,
            hdl_toplevel=self.testbench.dut.recipe.hdl_toplevel,
            test_module=self.testbench.test_module,
            testcase=self.test_name,
            waves=self.testbench.dut.waves,
            test_dir=test_dir,
            log_file=str(test_dir / 'cocotb.log'),
        )

class CocotbDUT(ABC):

    @classmethod
    @abstractmethod
    def recipe(cls) -> DUTRecipe:
        ...

@dataclass
class ReportSection:
    title: str
    content: str
