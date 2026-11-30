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

from .testcases.nitpicking import (
    single_invalidation,
    replacement,
)

from .testcases.random import (
    icache_randomised_test,
)

from .testcases.simulataneous_fetch_and_invalidate import (
    simultaneous_fetch_and_invalidate,
    invalidate_mid_refill,
)

__all__ = [
    "single_invalidation",
    "replacement",
    "icache_randomised_test",
    "simultaneous_fetch_and_invalidate",
    "invalidate_mid_refill",
]
