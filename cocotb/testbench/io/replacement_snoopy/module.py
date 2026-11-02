from forastero import BaseBench
from ...forastero_utils.module import BaseBenchModule

from .io import ReplacementSnoopyIO
from .monitor import ReplacementSnoopyMonitor


class ReplacementSnoopyModule(BaseBenchModule):

    def on_init(self, target: BaseBench):
        io = ReplacementSnoopyIO(target.dut, 'replacement')

        target.register(
            'replacement_snoopy_monitor',
            ReplacementSnoopyMonitor(target, io, target.clk, target.rst),
            scoreboard=False,
        )
