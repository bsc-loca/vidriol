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
# File       : conftest.py
# Author     : Nara Díaz
# Maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
# -----------------------------------------------------------------------------

import bisect
from collections.abc import Iterable
from functools import cached_property
from io import StringIO, TextIOBase
from typing import Optional

from bsc_pytest_cocotb.plugin import ReportSection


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
            if 'Mismatch' in line or 'Packet at head' in line:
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
        analysis.write_split_style(set([culprit]), ret)
        write()
        write()

    if len(analysis.culprits) > 1:
        write('Combined log history')
        write('====================')
        write()
        analysis.write_split_style(analysis.culprits, ret)

    return ret.getvalue()


def pytest_bsc_cocotb_analyze_logs(log_file: TextIOBase) -> Iterable[ReportSection]:
    if analysis := generate_log_analysis(log_file):
        yield ReportSection('Log analysis', analysis)
