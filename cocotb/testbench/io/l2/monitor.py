from typing import Callable
from cocotb.triggers import ReadOnly, NextTimeStep, RisingEdge
from forastero import BaseMonitor

from .transaction import RefillRequest


class RefillMonitor(BaseMonitor):
    async def monitor(self, capture: Callable) -> None:
        while True:
            await RisingEdge(self.clk)

            # De-acknowledge the previous request
            self.io.set('frsp_noc_ack', 0)
            await ReadOnly()

            if self.io.get('freq_valid') == 0:
                continue

            request = RefillRequest(
                id=self.io.get('freq_id'),
                address=self.io.get('freq_paddr'),
                non_cacheable=self.io.get('freq_nc_req'),
            )
            self.log.info('Received refill request with id %d for 0x%x (nc=%d)', request.id, request.address, request.non_cacheable)
            capture(request)

            # acknowledge the request
            await NextTimeStep()
            self.io.set('frsp_noc_ack', 1)
