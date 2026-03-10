from cocotb.triggers import ClockCycles
import forastero
from forastero import DriverEvent, SeqContext, SeqProxy

from .transaction import InvalidationRequest, L2ToHPICTransaction
from .driver import L2ToHPICDriver


@forastero.sequence()
@forastero.requires('l2_to_hpic_driver', L2ToHPICDriver)
async def random_invalidation_sequence(
    ctx: SeqContext,
    l2_to_hpic_driver: SeqProxy[L2ToHPICDriver],
    repetitions: int = 10,
):
    for _ in range(repetitions):
        # Wait random amount of time between requests
        await ClockCycles(ctx.clk, ctx.random.randint(15, 50))

        # Generate a new request
        addr = ctx.random.randint(0, 0xFFFFF) & (~0x3f)  # Align to 64B
        request = InvalidationRequest(address=addr)
        async with ctx.lock(l2_to_hpic_driver):
            await l2_to_hpic_driver.enqueue(
                L2ToHPICTransaction(invalidation_request=request),
                wait_for=DriverEvent.POST_DRIVE,
            ).wait()
