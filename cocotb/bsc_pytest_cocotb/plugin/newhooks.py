from collections.abc import Iterable
from dataclasses import dataclass
from io import TextIOBase

import pytest


@dataclass
class ReportSection:
    title: str
    content: str


@pytest.hookspec()
def pytest_bsc_cocotb_analyze_logs(log_file: TextIOBase) -> Iterable[ReportSection]:
    ...
