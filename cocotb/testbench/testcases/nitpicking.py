"""Hand-written testcases for specific issues"""

from logging import Logger
from cocotb.triggers import ClockCycles
from forastero import DriverEvent, MonitorEvent

from ..io.l2.transaction import InvalidationRequest, L2ToVidriolTransaction
from ..io.core.transaction import CoreRequest
from ..testbench import TestbenchWithModel


@TestbenchWithModel.testcase()
async def single_invalidation(
    tb: TestbenchWithModel,
    log: Logger,
):
    """Test a single invalidation"""
    tb.dut.trsp_pma_i.value = 1  # Temp: hardcode TLB response to cacheable

    # Fill the cache entry
    tb.core_requestor.enqueue(CoreRequest(address=0x1000))
    await tb.core_monitor.wait_for(MonitorEvent.CAPTURE)
    await ClockCycles(tb.clk, 10)

    # Invalidate the cache entry
    await tb.l2_to_vidriol_driver.enqueue(
        L2ToVidriolTransaction(
            invalidation_request=InvalidationRequest(address=0x1000)
        ),
        wait_for=DriverEvent.POST_DRIVE,
    ).wait()
    await ClockCycles(tb.clk, 10)

    # Fetch again
    tb.core_requestor.enqueue(CoreRequest(address=0x1000))


@TestbenchWithModel.testcase()
@TestbenchWithModel.parameter('address_count', int)
@TestbenchWithModel.parameter('repetition_count', int)
async def replacement(
    tb: TestbenchWithModel,
    log: Logger,
    address_count: int = 30,
    repetition_count: int = 3,
    shuffle: bool = True,
):
    """Trigger a replacement"""
    tb.dut.trsp_pma_i.value = 1  # Temp: hardcode TLB response to cacheable

    BLOCK_OFFSET = 6
    INDEX_WIDTH = 6
    STRIDE = 1 << (BLOCK_OFFSET + INDEX_WIDTH)

    addresses = [i * STRIDE for i in range(address_count)]
    requests = [CoreRequest(address=address) for address in addresses] * repetition_count

    if shuffle:
        tb.random.shuffle(requests)

    tb.core_requestor.enqueue(requests)
