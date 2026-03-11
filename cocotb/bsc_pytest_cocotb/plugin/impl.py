from collections.abc import Iterable
from functools import cache
from pathlib import Path
from typing import Any
import cocotb.handle
from cocotb.regression import RegressionManager
from forastero.sequence import itertools
import pytest

from .newhooks import ReportSection

from ..data import TestbenchTest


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


def generate_test_invocation_details(item: pytest.Item) -> list[tuple[str, Any]]:
    tb_test: TestbenchTest = item.funcargs['tb_test']

    details = [
        ('build_dir', tb_test.testbench.dut.build_dir),
        ('hdl_toplevel', tb_test.testbench.dut.recipe.hdl_toplevel),
        ('test_module', tb_test.testbench.test_module),
        ('test_name', tb_test.test_name),
    ]

    if 'run_tb_test' in item.funcargs:
        test_dir = item.funcargs['tmp_path']
        details.extend([
            ('test_dir', test_dir),
            ('cocotb_log_file', test_dir / 'cocotb.log'),
            ('sim_log_file', test_dir / 'sim.log'),
            ('wave_file', test_dir / 'dump.vcd'),
        ])

    return details


def generate_test_invocation_details_report(details: list[tuple[str, Any]]) -> str:
    return '\n'.join(f'{key}: {value}' for key, value in details)


def add_plugin_report_sections(report: pytest.TestReport, item: pytest.Item) -> pytest.TestReport:
    raw_details = generate_test_invocation_details(item)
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
