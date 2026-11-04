from cocotb.triggers import NextTimeStep, RisingEdge
from forastero import BaseDriver

from .transaction import L2ToVidriolTransaction, RefillResponse, InvalidationRequest


class L2ToVidriolDriver(BaseDriver):
    async def drive(self, obj: L2ToVidriolTransaction):
        await NextTimeStep()
        if obj.refill_response is not None:
            await self.drive_refill_response(obj.refill_response)
        if obj.invalidation_request is not None:
            await self.drive_invalidation_request(obj.invalidation_request)

    async def drive_refill_response(self, obj: RefillResponse):
        self.io.set('frsp_valid', 1)
        self.io.set('frsp_id', obj.id)
        self.io.set('frsp_data', obj.data)

        await RisingEdge(self.clk)
        self.log.info('Sent refill response for id %d with data 0x%x', obj.id, obj.data)

        self.io.set('frsp_valid', 0)

    async def drive_invalidation_request(self, obj: InvalidationRequest) -> None:
        self.io.set('frsp_valid', 1)
        self.io.set('frsp_inv_valid', 1)
        self.io.set('frsp_inv_paddr', obj.address)

        await RisingEdge(self.clk)
        self.log.info('Sent invalidation request for address 0x%x', obj.address)

        self.io.set('frsp_valid', 0)
        self.io.set('frsp_inv_valid', 0)
