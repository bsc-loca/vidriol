from dataclasses import dataclass

from forastero import BaseTransaction


@dataclass(kw_only=True)
class CoreRequest(BaseTransaction):
    address: int


@dataclass(kw_only=True)
class CoreResponse(BaseTransaction):
    address: int
    data: int
