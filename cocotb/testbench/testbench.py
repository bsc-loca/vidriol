from .forastero_utils import BaseModularBench, require_module, require_model

from .io.core import CoreModule
from .io.mmu import MmuModule
from .io.l2 import L2Module
from .io.replacement_snoopy import ReplacementSnoopyModule

from .models import RandomizedMemoryModel, ICacheModel


@require_module(CoreModule)
@require_module(MmuModule)
@require_module(L2Module)
@require_module(ReplacementSnoopyModule)
class Testbench(BaseModularBench):
    def __init__(self, dut):
        super().__init__(
            dut,
            clk=dut.clk_i,
            rst=dut.rstn_i, rst_active_high=False,
        )


@require_model(RandomizedMemoryModel)
@require_model(ICacheModel)
class TestbenchWithModel(Testbench):
    pass
