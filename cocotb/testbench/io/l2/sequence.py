from cocotb.triggers import ClockCycles
import forastero
from forastero import DriverEvent, SeqContext, SeqProxy

from .transaction import InvalidationRequest
from .requestor import InvalidationRequestor


@forastero.sequence()
@forastero.requires('invalidation_requestor', InvalidationRequestor)
async def random_invalidation_sequence(
    ctx: SeqContext,
    invalidation_requestor: SeqProxy[InvalidationRequestor],
    repetitions: int = 10,
):
    for _ in range(repetitions):
        # Wait random amount of time between requests
        await ClockCycles(ctx.clk, ctx.random.randint(15, 50))

        # Generate a new request
        addr = ctx.random.randint(0, 0xFFFFF) & (~0x3f)  # Align to 64B
        request = InvalidationRequest(address=addr)
        async with ctx.lock(invalidation_requestor):
            await invalidation_requestor.enqueue(
                request,
                wait_for=DriverEvent.POST_DRIVE,
            ).wait()
