from logging import Logger
from enum import Enum, auto


class FetchResult(Enum):
    Hit = auto()
    MissWithFill = auto()
    MissMatchingOutstandingFill = auto()


class Model:
    """Simple model of the L1 instruction cache for verification."""
    def __init__(self, logger: Logger):
        self.logger = logger

        self.cache = {}
        self.valid = set()
        self.outstanding_fills = set()

    def fetch(self, addr):
        self.logger.info('Fetching address 0x%x (hit=%s,outstanding=%s)', addr, addr in self.valid, addr in self.outstanding_fills)

        if addr in self.valid:
            return self.cache.get(addr, 0), FetchResult.Hit

        if addr in self.outstanding_fills:
            return 0, FetchResult.MissMatchingOutstandingFill

        self.outstanding_fills.add(addr)
        return 0, FetchResult.MissWithFill

    def refill(self, addr, data):
        self.logger.info('Refilling address 0x%x with 0x%x', addr, data)

        self.outstanding_fills.remove(addr)
        self.cache[addr] = data
        self.valid.add(addr)

    def invalidate(self, addr):
        self.logger.info('Invalidating address 0x%x', addr)

        if addr in self.valid:
            self.valid.remove(addr)

    def replace(self, addr):
        if addr not in self.valid:
            return

        self.logger.info('Replacing address 0x%x', addr)

        self.valid.remove(addr)
