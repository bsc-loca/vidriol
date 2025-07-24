import bisect
from functools import cache, cached_property
from io import StringIO, TextIOBase
from pathlib import Path
from typing import Any, Optional
from cocotb.regression import RegressionManager
import pytest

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


class LogAnalysisEntry:
    culprit: str
    timestamp: int
    model: bool
    message: str

    def __init__(self, culprit: str, log_line: str):
        self.culprit = culprit

        timestamp, level, logger, *message = log_line.split()
        self.timestamp = int(float(timestamp[:-2]))
        self.model = logger == 'tb.model'
        self.message = ' '.join(message)

        if level in ['WARNING', 'ERROR']:
            self.message = f'[{level}] {self.message}'

    def __repr__(self) -> str:
        source = 'MODEL' if self.model else 'DUT'
        return f'{self.timestamp}\t\t[{source}]\t\t{self.message}'


class LogAnalysis:
    entries: dict[str, list[LogAnalysisEntry]]

    @staticmethod
    def _find_culprits(log_file: TextIOBase) -> set[str]:
        log_file.seek(0)
        culprits = []

        while line := log_file.readline():
            if 'Mismatch' in line or 'Packet at head' in line:
                break
        while line := log_file.readline():
            if 'address' not in line:
                continue

            culprits = line.split('|')[2:4]
            culprits = [c.strip().lower() for c in culprits]
            break

        return set(c for c in culprits if c.strip() != '')

    @staticmethod
    def _filter_entries(log_file: TextIOBase, culprits: set[str]) -> dict[str, list[LogAnalysisEntry]]:
        log_file.seek(0)
        entries = {c: [] for c in culprits}

        while line := log_file.readline():
            if 'Mismatch' in line or 'tb.scoreboard' in line:
                break

            for culprit in culprits:
                if culprit not in line.lower():
                    continue

                entries[culprit].append(LogAnalysisEntry(culprit, line))

        return entries

    def __init__(self, log_file: TextIOBase):
        culprits = self._find_culprits(log_file)
        self.entries = self._filter_entries(log_file, culprits)

    @property
    def culprits(self) -> set[str]:
        return set(self.entries.keys())

    @cached_property
    def merged_entries(self) -> list[LogAnalysisEntry]:
        entries: list[LogAnalysisEntry] = []
        for culprit in self.culprits:
            for entry in self.entries[culprit]:
                bisect.insort(entries, entry, key=lambda x: x.timestamp)

        return entries

    def write_split_style(self, culprits: set[str], out: TextIOBase):
        timestamp = 0
        dut_entries = []
        model_entries = []

        timestamp_len = len(str(max(entry.timestamp for entry in self.merged_entries)))
        message_width = max(len(entry.message) for entry in self.merged_entries)

        out.write(f'{"cycle":<{timestamp_len}}\t\t{"DUT / TB":<{message_width}}\t\t{"MODEL":<{message_width}}\n')
        out.write(f'{"-"*timestamp_len}\t\t{"-"*message_width}\t\t{"-"*message_width}\n')

        def write_timestamp():
            timestamp_str = str(timestamp).rjust(timestamp_len)
            max_len = max(len(dut_entries), len(model_entries))

            for i in range(max_len):
                dut_entry = dut_entries[i].message if i < len(dut_entries) else ''
                model_entry = model_entries[i].message if i < len(model_entries) else ''

                out.write(f'{timestamp_str:<{timestamp_len}}\t\t{dut_entry:<{message_width}}\t\t{model_entry:<{message_width}}\n')
                timestamp_str = ' '

        for entry in self.merged_entries:
            if entry.culprit not in culprits:
                continue

            if entry.timestamp != timestamp:
                write_timestamp()
                timestamp = entry.timestamp
                dut_entries = []
                model_entries = []

            if entry.model:
                model_entries.append(entry)
            else:
                dut_entries.append(entry)

        write_timestamp()


def generate_log_analysis(log_file: TextIOBase) -> Optional[str]:
    ret = StringIO()

    def write(msg: str = ''):
        ret.write(msg)
        ret.write('\n')

    analysis = LogAnalysis(log_file)
    if not analysis.entries:
        return None

    write(f'> Plausible culprits: {", ".join(analysis.culprits)}')
    write()

    for culprit in analysis.culprits:
        write(f'Log history for address {culprit}')
        write('===============================')
        write()
        analysis.write_split_style([culprit], ret)
        write()
        write()

    if len(analysis.culprits) > 1:
        write('Combined log history')
        write('====================')
        write()
        analysis.write_split_style(analysis.culprits, ret)

    return ret.getvalue()


def add_plugin_report_sections(report: pytest.TestReport, item: pytest.Item) -> pytest.TestReport:
    raw_details = generate_test_invocation_details(item)
    details = {k: v for (k, v) in raw_details}

    if log_file := details.get('sim_log_file'):
        assert isinstance(log_file, Path)

        if log_file.is_file():
            with open(log_file, 'r') as f:
                if analysis := generate_log_analysis(f):
                    report.sections.append(('Log analysis', analysis))

    report.sections.append(('Test invocation details', generate_test_invocation_details_report(raw_details)))

    return report
