from cocotb.triggers import ReadWrite, RisingEdge
from forastero import BaseDriver

from .transaction import CoreRequest


class CoreRequestor(BaseDriver):
    async def drive(self, obj: CoreRequest) -> None:
        await ReadWrite()

        while self.io.get('drsp_ready') != 1:
            self.log.debug('Cycle skipped waiting for ready signal')
            await RisingEdge(self.clk)
            await ReadWrite()

        self.io.set('dreq_valid', 1)
        self.io.set('dreq_xaddr', obj.address)
        self.tb.dut.trsp_ppn_i.value = obj.address >> 12  # TEMP hack

        await RisingEdge(self.clk)
        self.log.info('Sent fetch request for address 0x%x', obj.address)

        self.io.set('dreq_valid', 0)
