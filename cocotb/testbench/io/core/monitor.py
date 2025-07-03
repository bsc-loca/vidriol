
from typing import Callable
from cocotb.triggers import RisingEdge
from forastero import BaseMonitor

from .transaction import CoreResponse


class CoreMonitor(BaseMonitor):
    async def monitor(self, capture: Callable) -> None:
        while True:
            await RisingEdge(self.clk)

            if self.io.get('drsp_valid') == 0:
                continue

            response = CoreResponse(
                data=self.io.get('drsp_data'),
            )
            self.log.info('Fetched data: 0x%x', response.data)
            capture(response)
