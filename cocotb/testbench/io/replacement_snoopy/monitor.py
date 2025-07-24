from typing import Callable
from cocotb.triggers import ReadOnly, RisingEdge
from forastero import BaseMonitor

from .transaction import Replacement


class ReplacementSnoopyMonitor(BaseMonitor):
    async def monitor(self, capture: Callable) -> None:
        while True:
            await RisingEdge(self.clk)
            await ReadOnly()

            if self.io.get('valid') == 0:
                continue

            replacement = Replacement(
                address=self.io.get('addr'),
            )
            self.log.info('Detected replacement of address 0x%x', replacement.address)
            capture(replacement)
