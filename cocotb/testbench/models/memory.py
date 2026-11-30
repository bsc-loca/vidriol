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
# File       : memory.py
# Author     : Nara Díaz
# Maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
# -----------------------------------------------------------------------------

from abc import abstractmethod
from collections.abc import Iterator
from dataclasses import dataclass
from typing import Sequence

from ..io.l2.monitor import RefillMonitor
from ..io.l2.transaction import L2ToVidriolTransaction, RefillRequest, RefillResponse

from ..forastero_utils.model import BaseModel, ModelStimulus, ModelAction, ComponentStimulus


class BaseMemoryModel(BaseModel):

    @dataclass
    class Response:
        data: int
        latency: int = 0

    @property
    def required_stimuli(self) -> Sequence[ComponentStimulus]:
        return [('refill_monitor', RefillMonitor)]

    def handle(self, stimulus: ModelStimulus) -> Iterator[ModelAction]:
        assert stimulus.source_name == 'refill_monitor'
        assert isinstance(stimulus.transaction, RefillRequest)

        response = self.read(stimulus.transaction.address)

        response_transaction = L2ToVidriolTransaction(
            refill_response=RefillResponse(
                id=stimulus.transaction.id,
                data=response.data
            )
        )
        yield ModelAction(
            'l2_to_vidriol_driver', response_transaction,
            after_cycles=response.latency
        )

    @abstractmethod
    def read(self, address: int) -> Response:
        ...


class RandomizedMemoryModel(BaseMemoryModel):
    min_latency: int
    max_latency: int

    def __init__(self, min_latency: int = 5, max_latency: int = 20):
        self.min_latency = min_latency
        self.max_latency = max_latency

    def read(self, address: int) -> BaseMemoryModel.Response:
        return BaseMemoryModel.Response(
            data=self.random.randint(0, 0xffff),
            latency=self.random.randint(self.min_latency, self.max_latency),
        )
