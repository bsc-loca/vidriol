from forastero import BaseBench
from ...forastero_utils.module import BaseBenchModule

from .io import L2IO
from .driver import L2ToVidriolDriver
from .monitor import RefillMonitor


class L2Module(BaseBenchModule):

    def on_init(self, target: BaseBench):
        io = L2IO(target.dut, None)

        target.register(
            'l2_to_vidriol_driver',
            L2ToVidriolDriver(target, io, target.clk, target.rst),
        )
        target.register(
            'refill_monitor',
            RefillMonitor(target, io, target.clk, target.rst),
            sb_timeout_ns=5,
            sb_polling_ns=1,
        )

