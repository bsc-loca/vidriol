from logging import Logger

from forastero import MonitorEvent
from forastero.bench import ClockCycles

from ..testbench import TestbenchWithModel
from ..io.core.transaction import CoreRequest
from ..io.l2.transaction import L2ToHPICTransaction, InvalidationRequest


@TestbenchWithModel.testcase()
async def simultaneous_fetch_and_invalidate(
    tb: TestbenchWithModel,
    log: Logger,
):
    tb.dut.trsp_pma_i.value = 1  # Temp: hardcode TLB response to cacheable

    # Fill the cache entry
    tb.core_requestor.enqueue(CoreRequest(address=0x1000))
    await tb.core_monitor.wait_for(MonitorEvent.CAPTURE)
    await ClockCycles(tb.clk, 10)

    # Fetch and invalidate at the same time
    tb.core_requestor.enqueue(CoreRequest(address=0x1000))
    tb.l2_to_hpic_driver.enqueue(L2ToHPICTransaction(invalidation_request=InvalidationRequest(address=0x1000)))


@TestbenchWithModel.testcase()
async def invalidate_before_fetch(
    tb: TestbenchWithModel,
    log: Logger,
):
    tb.dut.trsp_pma_i.value = 1  # Temp: hardcode TLB response to cacheable

    # Fill the cache entry
    tb.core_requestor.enqueue(CoreRequest(address=0x1000))
    await tb.core_monitor.wait_for(MonitorEvent.CAPTURE)
    await ClockCycles(tb.clk, 10)

    # Invalidate, then fetch
    tb.core_requestor.enqueue(CoreRequest(address=0x1000))
    await ClockCycles(tb.clk, 1)
    tb.l2_to_hpic_driver.enqueue(L2ToHPICTransaction(invalidation_request=InvalidationRequest(address=0x1000)))


@TestbenchWithModel.testcase()
async def invalidate_mid_refill(
    tb: TestbenchWithModel,
    log: Logger,
):
    tb.dut.trsp_pma_i.value = 1  # Temp: hardcode TLB response to cacheable

    # Start fetch and wait for the refill to start
    tb.core_requestor.enqueue(CoreRequest(address=0x1000))
    await tb.refill_monitor.wait_for(MonitorEvent.CAPTURE)

    # Send the invalidation
    tb.l2_to_hpic_driver.enqueue(L2ToHPICTransaction(invalidation_request=InvalidationRequest(address=0x1000)))