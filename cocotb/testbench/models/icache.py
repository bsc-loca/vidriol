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
# File       : icache.py
# Author     : Nara Díaz
# Maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
# -----------------------------------------------------------------------------

from abc import abstractmethod
from functools import cached_property
from logging import Logger
from typing import Iterator, Optional, Sequence

from ..forastero_utils.model import BaseModel, ComponentStimulus, ModelAction, ModelScoreboardReference, ModelStimulus, ModelModuleStimulus

from ..io.core.monitor import CoreMonitor
from ..io.core.requestor import CoreRequestor
from ..io.core.transaction import CoreRequest, CoreResponse

from ..io.l2.driver import L2ToVidriolDriver
from ..io.l2.transaction import InvalidationRequest, L2ToVidriolTransaction, RefillRequest, RefillResponse

from ..io.replacement_snoopy.monitor import ReplacementSnoopyMonitor
from ..io.replacement_snoopy.transaction import Replacement


class BaseICacheModel(BaseModel):

    @cached_property
    def logger(self) -> Logger:
        return self.module.target.fork_log('model')

    @property
    def required_stimuli(self) -> Sequence[ComponentStimulus | ModelModuleStimulus]:
        return [
            ('core_requestor', CoreRequestor),
            ('core_monitor', CoreMonitor),
            ('l2_to_vidriol_driver', L2ToVidriolDriver),
            ('replacement_snoopy_monitor', ReplacementSnoopyMonitor),
        ]

    def handle(self, stimulus: ModelStimulus) -> Iterator[ModelAction | ModelScoreboardReference]:
        if stimulus.source_name == 'core_requestor':
            assert isinstance(stimulus.transaction, CoreRequest)
            self.logger.info('Received fetch request for address 0x%x', stimulus.transaction.address)
            if result := self.fetch(stimulus.transaction):
                self.logger.info('Issued refill request for address 0x%x with id %d', result.address, result.id)
                yield ModelScoreboardReference('refill_monitor', result)

        elif stimulus.source_name == 'core_monitor':
            assert isinstance(stimulus.transaction, CoreResponse)
            if result := self.get_fetch_response():
                self.logger.info('Fetched address 0x%x with data 0x%x', result.address, result.data)
                yield ModelScoreboardReference('core_monitor', result)
            else:
                self.logger.warning('No fetch response available for address 0x%x', stimulus.transaction.address)

        elif stimulus.source_name == 'l2_to_vidriol_driver':
            assert isinstance(stimulus.transaction, L2ToVidriolTransaction)

            if stimulus.transaction.refill_response is not None:
                self.logger.info('Received refill response with id %d and data 0x%x', stimulus.transaction.refill_response.id, stimulus.transaction.refill_response.data)
                if request := self.refill(stimulus.transaction.refill_response):
                    self.logger.info('Refilled cache at address 0x%x with data: 0x%x', request.address, stimulus.transaction.refill_response.data)

            elif stimulus.transaction.invalidation_request is not None:
                self.logger.info('Received invalidation request for address 0x%x', stimulus.transaction.invalidation_request.address)
                if result := self.invalidate(stimulus.transaction.invalidation_request):
                    self.logger.info('Issued refill request for address 0x%x with id %d', result.address, result.id)
                    yield ModelScoreboardReference('refill_monitor', result)

        elif stimulus.source_name == 'replacement_snoopy_monitor':
            assert isinstance(stimulus.transaction, Replacement)
            self.logger.info('Applying snooped eviction of address 0x%x', stimulus.transaction.address)
            self.evict(stimulus.transaction)

    @abstractmethod
    def fetch(self, request: CoreRequest) -> Optional[RefillRequest]:
        ...

    @abstractmethod
    def get_fetch_response(self) -> Optional[CoreResponse]:
        ...

    @abstractmethod
    def refill(self, response: RefillResponse) -> Optional[RefillRequest]:
        ...

    @abstractmethod
    def invalidate(self, request: InvalidationRequest) -> Optional[RefillRequest]:
        ...

    @abstractmethod
    def evict(self, replacement: Replacement):
        ...


class ICacheModel(BaseICacheModel):
    cache: dict[int, int]
    core_request_queue: list[CoreRequest]
    free_fill_request_ids: list[bool]
    current_fill_requests: list[RefillRequest]

    def __init__(self):
        self.cache = {}
        self.core_request_queue = []
        self.free_fill_request_ids = [True] * 16
        self.current_fill_requests = []

    def _emit_fill_request(self, address: int) -> RefillRequest:
        first_free_id = self.free_fill_request_ids.index(True)
        refill_request = RefillRequest(
            id=first_free_id,
            address=address,
            non_cacheable=False
        )

        self.free_fill_request_ids[first_free_id] = False
        self.current_fill_requests.append(refill_request)
        return refill_request

    def fetch(self, request: CoreRequest) -> Optional[RefillRequest]:
        self.core_request_queue.append(request)

        cache_hit = request.address in self.cache.keys()
        self.logger.info('Fetch request for address 0x%x is a %s', request.address, 'HIT' if cache_hit else 'MISS')

        if not cache_hit:
            return self._emit_fill_request(request.address)

    def get_fetch_response(self) -> Optional[CoreResponse]:
        if not self.core_request_queue:
            self.logger.warning('No in-flight request to respond')
            return None

        request = self.core_request_queue[0]

        if request.address in self.cache.keys():
            response = CoreResponse(
                address=request.address,
                data=self.cache[request.address]
            )

            self.core_request_queue.remove(request)
            return response

    def refill(self, response: RefillResponse) -> Optional[RefillRequest]:
        matching_requests = [x for x in self.current_fill_requests if x.id == response.id]
        if not matching_requests:
            self.logger.warning('Received refill response %s with no matching request', response)
            return

        assert len(matching_requests) == 1
        request = matching_requests[0]
        self.current_fill_requests.remove(request)
        self.free_fill_request_ids[response.id] = True

        self.cache[request.address] = response.data
        return request

    def invalidate(self, request: InvalidationRequest) -> Optional[RefillRequest]:
        self.cache.pop(request.address, None)

        in_flight_requests = [x for x in self.core_request_queue if x.address == request.address]
        in_flight_fills = [x for x in self.current_fill_requests if x.address == request.address]
        if in_flight_requests and not in_flight_fills:
            return self._emit_fill_request(request.address)

    def evict(self, replacement: Replacement):
        self.cache.pop(replacement.address, None)
