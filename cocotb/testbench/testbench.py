from forastero import BaseBench

from .io.core import CoreIO
from .io.mmu import MmuIO
from .io.l2 import L2IO

from .model import Model

class Testbench(BaseBench):
    core_io: CoreIO
    mmu_io: MmuIO
    l2_io: L2IO

    def __init__(self, dut):
        super().__init__(dut, clk=dut.clk_i, rst=dut.rstn_i, rst_active_high=False)

        self.core_io = CoreIO(dut, None)
        self.mmu_io = MmuIO(dut, None)
        self.l2_io = L2IO(dut, None)


class TestbenchWithModel(Testbench):
    model: Model

    def __init__(self, dut):
        super().__init__(dut)

        self.model = Model()
