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
