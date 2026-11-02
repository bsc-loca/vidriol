from forastero import BaseBench
from ...forastero_utils.module import BaseBenchModule

from .io import CoreIO
from .requestor import CoreRequestor
from .monitor import CoreMonitor


class CoreModule(BaseBenchModule):

    def on_init(self, target: BaseBench):
        io = CoreIO(target.dut, None)

        target.register(
            'core_requestor',
            CoreRequestor(target, io, target.clk, target.rst)
        )

        target.register(
            'core_monitor',
            CoreMonitor(target, io, target.clk, target.rst)
        )
