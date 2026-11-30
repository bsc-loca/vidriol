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
# File       : __init__.py
# Author     : Nara Díaz
# Maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
# -----------------------------------------------------------------------------

__all__ = [
    # Fixtures
    "test_runner",
    "make_dut",
    "dut",
    "make_tb",
    "tb",
    "make_tb_test",
    "tb_test",
    "run_tb_test",

    # Hooks
    "pytest_configure",
    "pytest_addhooks",
    "pytest_generate_tests",
    "pytest_runtest_makereport",

    # Dataclasses
    "CocotbDUT",
    "DUTRecipe",
    "ReportSection",
]

from .fixtures import (
    test_runner,
    make_dut,
    dut,
    make_tb,
    tb,
    make_tb_test,
    tb_test,
    run_tb_test,
)

from .hooks import (
    pytest_configure,
    pytest_addhooks,
    pytest_generate_tests,
    pytest_runtest_makereport,
)

from .data import (
    CocotbDUT,
    DUTRecipe,
    ReportSection,
)
