from cocotb.triggers import ClockCycles
import forastero
from forastero import DriverEvent, SeqContext, SeqProxy

from .transaction import InvalidationRequest, L2ToVidriolTransaction
from .driver import L2ToVidriolDriver


@forastero.sequence()
@forastero.requires('l2_to_vidriol_driver', L2ToVidriolDriver)
async def random_invalidation_sequence(
    ctx: SeqContext,
    l2_to_vidriol_driver: SeqProxy[L2ToVidriolDriver],
    repetitions: int = 10,
):
    for _ in range(repetitions):
        # Wait random amount of time between requests
        await ClockCycles(ctx.clk, ctx.random.randint(15, 50))

        # Generate a new request
        addr = ctx.random.randint(0, 0xFFFFF) & (~0x3f)  # Align to 64B
        request = InvalidationRequest(address=addr)
        async with ctx.lock(l2_to_vidriol_driver):
            await l2_to_vidriol_driver.enqueue(
                L2ToVidriolTransaction(invalidation_request=request),
                wait_for=DriverEvent.POST_DRIVE,
            ).wait()
