from forastero import BaseBench
from ...forastero_utils.module import BaseBenchModule

from .io import MmuIO


class MmuModule(BaseBenchModule):

    def on_init(self, target: BaseBench):
        _io = MmuIO(target.dut, None)
