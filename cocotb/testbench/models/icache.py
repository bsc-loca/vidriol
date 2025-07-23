from functools import cached_property
from typing import Iterator, Sequence

from .memory import BaseMemoryModel

from ..forastero_utils.model import BaseModel, ComponentStimulus, ModelAction, ModelEventData, ModelScoreboardReference, ModelStimulus, ModelModuleStimulus

from ..io.core import CoreRequestor, CoreRequest, CoreResponse, CoreMonitor
from ..io.l2 import L2ToHPICDriver, RefillRequest, L2ToHPICTransaction
from ..io.replacement_snoopy import ReplacementSnoopyMonitor, Replacement

from ..model import FetchResult, Model


class ICacheModel(BaseModel):

    @cached_property
    def model(self):
        return Model(self.module.target.fork_log('model'))

    @property
    def required_stimuli(self) -> Sequence[ComponentStimulus | ModelModuleStimulus]:
        return [
            ('core_requestor', CoreRequestor),
            ('core_monitor', CoreMonitor),
            ('l2_to_hpic_driver', L2ToHPICDriver),
            ('replacement_snoopy_monitor', ReplacementSnoopyMonitor),
            ('memory_model', BaseMemoryModel)
        ]

    def handle(self, stimulus: ModelStimulus) -> Iterator[ModelAction | ModelScoreboardReference]:
        if stimulus.source_name == 'core_requestor':
            assert isinstance(stimulus.transaction, CoreRequest)
            yield from self.handle_core_request(stimulus.transaction)
        elif stimulus.source_name == 'core_monitor':
            assert isinstance(stimulus.transaction, CoreResponse)
            yield from self.handle_core_response(stimulus.transaction)
        elif stimulus.source_name == 'memory_model':
            assert isinstance(stimulus.transaction, ModelEventData)
            self.handle_refill_transaction(stimulus.transaction)
        elif stimulus.source_name == 'l2_to_hpic_driver':
            assert isinstance(stimulus.transaction, L2ToHPICTransaction)
            self.handle_invalidation_request(stimulus.transaction)
        elif stimulus.source_name == 'replacement_snoopy_monitor':
            assert isinstance(stimulus.transaction, Replacement)
            self.handle_replacement(stimulus.transaction)

    def handle_core_request(self, request: CoreRequest) -> Iterator[ModelAction | ModelScoreboardReference]:
        yield ModelAction(after_cycles=1)

        model_data, fetch_result = self.model.fetch(request.address)
        if fetch_result == FetchResult.MissWithFill:
            yield ModelScoreboardReference('refill_monitor', RefillRequest(address=request.address, non_cacheable=False))

    def handle_core_response(self, response: CoreResponse) -> Iterator[ModelScoreboardReference]:
        model_data, fetch_result = self.model.fetch(response.address)
        if fetch_result == FetchResult.Hit:
            yield ModelScoreboardReference('core_monitor', CoreResponse(address=response.address, data=model_data))

    def handle_refill_transaction(self, data: ModelEventData):
        assert isinstance(data.stimulus.transaction, RefillRequest)
        request = data.stimulus.transaction
        assert isinstance(data.action.transaction, L2ToHPICTransaction)
        assert data.action.transaction.refill_response is not None
        response = data.action.transaction.refill_response

        self.model.refill(int(request.address), int(response.data))

    def handle_invalidation_request(self, transaction: L2ToHPICTransaction):
        if transaction.invalidation_request is not None:
            self.model.invalidate(transaction.invalidation_request.address)

    def handle_replacement(self, replacement: Replacement):
        self.model.replace(replacement.address)
