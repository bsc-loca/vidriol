from collections.abc import Iterable
from io import TextIOBase

import pytest

from .data import ReportSection


@pytest.hookspec()
def pytest_bsc_cocotb_analyze_logs(log_file: TextIOBase) -> Iterable[ReportSection]:
    ...
