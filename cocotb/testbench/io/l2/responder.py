from cocotb.triggers import RisingEdge
from forastero import BaseDriver

from .transaction import RefillResponse


class RefillResponder(BaseDriver):
    async def drive(self, obj: RefillResponse) -> None:
        self.log.info('Sending refill response for id %d with data 0x%x', obj.id, obj.data)

        self.io.set('frsp_valid', 1)
        self.io.set('frsp_id', obj.id)
        self.io.set('frsp_data', obj.data)

        await RisingEdge(self.clk)

        self.io.set('frsp_valid', 0)
