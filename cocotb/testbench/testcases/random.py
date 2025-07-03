import random
from logging import Logger

import cocotb
from cocotb.handle import SimHandleBase
from cocotb.triggers import ClockCycles, First, RisingEdge, with_timeout
from forastero import DriverEvent, MonitorEvent

from ..testbench import TestbenchWithModel
from ..io.core import CoreRequest, CoreResponse, random_fetch_sequence
from ..io.l2 import RefillResponse, random_invalidation_sequence


#async def tlb_process():
#    while True:
#        await Timer(random.randint(10, 30), units="ns")
#        addr = random.randint(0, 0xFFFFF)
#        dut.fetch_addr.value = addr
#        dut.fetch_valid.value = 1
#        await RisingEdge(dut.clk_i)
#        dut.fetch_valid.value = 0
#        if dut.tlb_miss.value:
#            assert dut.stall.value == 1, "TLB miss should cause a stall"
#            await Timer(50, units="ns")  # Simulate TLB resolution
#            dut.tlb_ready.value = 1


#async def invalidation_process():
#    while True:
#        await Timer(random.randint(15, 50), units="ns")
#        addr = random.randint(0, 0xFFFFF)
#        dut.invalidate.value = 1
#        icache_model.invalidate(addr)
#        await RisingEdge(dut.clk_i)
#        dut.invalidate.value = 0
#        await RisingEdge(dut.clk_i)
#        assert dut.invalidate_ack.value == 1, "Invalidation should be acknowledged"


@TestbenchWithModel.testcase()
@TestbenchWithModel.parameter('num_fetches', int)
async def icache_randomised_test(tb: TestbenchWithModel, log: Logger, num_fetches: int = 1000):
    tb.dut.trsp_pma_i.value = 1  # Temp: hardcode TLB response to cacheable

    # Start concurrent tasks
    #cocotb.start_soon(tlb_process())
    #cocotb.start_soon(invalidation_process())

    tb.schedule(
        random_fetch_sequence(
            core_requestor=tb.core_requestor,
            repetitions=num_fetches,
        ),
    )
    tb.schedule(
        random_invalidation_sequence(
            invalidation_requestor=tb.invalidation_requestor,
            repetitions=num_fetches,
        ),
        blocking=False,  # Don't care about invalidations after last fetch
    )
