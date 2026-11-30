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
# File       : hooks.py
# Author     : Nara Díaz
# Maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
# -----------------------------------------------------------------------------

import warnings
import pytest
import traceback

from . import impl
from .data import CocotbDUT


@pytest.hookimpl
def pytest_configure(config: pytest.Config):
    config.addinivalue_line(
        'markers', 'cocotb_test_module(test_module): cocotb test, parameter indicates the python test module.'
    )


@pytest.hookimpl
def pytest_addhooks(pluginmanager: pytest.PytestPluginManager):
    from . import newhooks

    pluginmanager.add_hookspecs(newhooks)


@pytest.hookimpl
def pytest_generate_tests(metafunc: pytest.Metafunc):
    if 'tb_test' in metafunc.fixturenames:
        test_names = impl.discover_tests_in_item(metafunc.definition)
        metafunc.parametrize(
            'tb_test', list(test_names),
            indirect=True,
            scope='function'
        )


@pytest.hookimpl(wrapper=True, tryfirst=True)
def pytest_runtest_makereport(item: pytest.Item, call: pytest.CallInfo[None]):
    report: pytest.TestReport = yield

    if not isinstance(item, pytest.Function):
        return report

    if report.failed and isinstance(item.instance, CocotbDUT):
        try:
            report = impl.add_plugin_report_sections(report, item)
        except Exception as e:
            tb = traceback.format_exc()
            warnings.warn(f'Failed to add plugin report sections: {e}\n{tb}', RuntimeWarning, stacklevel=2)

    return report
