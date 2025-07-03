
from cocotb.triggers import RisingEdge
from forastero import BaseDriver

from .transaction import InvalidationRequest


class InvalidationRequestor(BaseDriver):
    async def drive(self, obj: InvalidationRequest) -> None:
        self.log.info('Sending invalidation request for address 0x%x', obj.address)

        self.io.set('valid', 1)
        self.io.set('paddr', obj.address)

        await RisingEdge(self.clk)

        self.io.set('valid', 0)
