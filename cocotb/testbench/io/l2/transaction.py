from dataclasses import dataclass, field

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
