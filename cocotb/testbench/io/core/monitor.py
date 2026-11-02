from typing import Callable
from cocotb.triggers import NextTimeStep, ReadOnly, RisingEdge
from forastero import BaseMonitor

from .transaction import CoreResponse


class CoreMonitor(BaseMonitor):
    async def monitor(self, capture: Callable) -> None:
        while True:
            await RisingEdge(self.clk)
            await ReadOnly()

            if self.io.get('drsp_valid') == 0:
                continue

            response = CoreResponse(
                data=self.io.get('drsp_data'),
                address=self.io.get('drsp_xaddr'),
            )
            # FIXME: Capture is delayed to allow the refill to be processed first,
            #        this should be replaced with some sort of synchronization
            await NextTimeStep()
            self.log.info('Fetched 0x%x with data: 0x%x', response.address, response.data)
            capture(response)
