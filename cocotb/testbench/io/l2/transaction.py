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
# File       : transaction.py
# Author     : Nara Díaz
# Maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
# -----------------------------------------------------------------------------

from dataclasses import dataclass, field
from typing import Optional

from forastero import BaseTransaction


@dataclass(kw_only=True)
class RefillRequest(BaseTransaction):
    id: int = field(default=0, compare=False)
    address: int
    non_cacheable: bool


@dataclass(kw_only=True)
class RefillResponse(BaseTransaction):
    id: int
    data: int


@dataclass(kw_only=True)
class InvalidationRequest(BaseTransaction):
    address: int


@dataclass(kw_only=True)
class L2ToVidriolTransaction(BaseTransaction):
    refill_response: Optional[RefillResponse] = field(default=None)
    invalidation_request: Optional[InvalidationRequest] = field(default=None)

    def __post_init__(self):
        # Ensure union-like behaviour
        assert self.refill_response is not None or self.invalidation_request is not None
        assert self.refill_response is None or self.invalidation_request is None
