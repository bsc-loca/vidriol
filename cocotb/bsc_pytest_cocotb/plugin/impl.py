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
# File       : impl.py
# Author     : Nara Díaz
# Maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
# -----------------------------------------------------------------------------

from functools import cache
from pathlib import Path
from typing import Any, TYPE_CHECKING
import cocotb.handle  # pyright: ignore[reportUnusedImport] # noqa: F401 # reason: needed to break import cycle
from cocotb.regression import RegressionManager
from forastero.sequence import itertools
import pytest

from .data import TestbenchTest

if TYPE_CHECKING:
    from .data import ReportSection
    from collections.abc import Iterable


@cache
def _discover_tests_in_module(test_module: str) -> set[str]:
    with pytest.MonkeyPatch.context() as ctx:
        ctx.setattr('cocotb.RANDOM_SEED', 0, raising=False)

        regression_manager = RegressionManager()
        regression_manager.discover_tests(test_module)
        return set(x.name for x in regression_manager._test_queue)


def discover_tests_in_item(item: pytest.Item) -> set[str]:
    tests = set()

    for test_module in item.iter_markers(name='cocotb_test_module'):
        tests.update(_discover_tests_in_module(test_module.args[0]))

    return tests


def generate_test_invocation_details(tb_test: TestbenchTest) -> list[tuple[str, Any]]:
    return [
        ('build_dir', tb_test.testbench.dut.build_dir),
        ('hdl_toplevel', tb_test.testbench.dut.recipe.hdl_toplevel),
        ('test_module', tb_test.testbench.test_module),
        ('test_name', tb_test.test_name),
    ]

def generate_test_run_details(test_dir: Path) -> list[tuple[str, Any]]:
    return [
        ('test_dir', test_dir),
        ('cocotb_log_file', test_dir / 'cocotb.log'),
        ('sim_log_file', test_dir / 'sim.log'),
        ('wave_file', test_dir / 'dump.vcd'),
    ]

def generate_test_item_details(item: pytest.Function) -> list[tuple[str, Any]]:
    details = []

    if (tb_test := item.funcargs.get('tb_test')) and isinstance(tb_test, TestbenchTest):
        details.extend(generate_test_invocation_details(tb_test))

        if 'run_tb_test' in item.funcargs and (test_dir := item.funcargs.get('tmp_path')) and isinstance(test_dir, Path):
            details.extend(generate_test_run_details(test_dir))

    return details

def generate_test_invocation_details_report(details: list[tuple[str, Any]]) -> str:
    return '\n'.join(f'{key}: {value}' for key, value in details)


def add_plugin_report_sections(report: pytest.TestReport, item: pytest.Function) -> pytest.TestReport:
    raw_details = generate_test_item_details(item)
    details = {k: v for (k, v) in raw_details}

    if log_file := details.get('sim_log_file'):
        assert isinstance(log_file, Path)

        if log_file.is_file():
            with open(log_file, 'r') as f:
                analysis: list[Iterable[ReportSection]] = item.config.hook.pytest_bsc_cocotb_analyze_logs(log_file=f)
                flat_analysis = itertools.chain(*analysis)
                for section in flat_analysis:
                    report.sections.append((section.title, section.content))

    report.sections.append(('Test invocation details', generate_test_invocation_details_report(raw_details)))

    return report
