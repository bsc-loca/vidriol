from cocotb.triggers import ClockCycles
import forastero
from forastero import DriverEvent, SeqContext, SeqProxy

from .requestor import CoreRequestor
from .transaction import CoreRequest


@forastero.sequence()
@forastero.requires('core_requestor', CoreRequestor)
async def random_fetch_sequence(
    ctx: SeqContext,
    core_requestor: SeqProxy[CoreRequestor],
    repetitions: int = 10,
):
    for _ in range(repetitions):
        # Wait random amount of time between requests
        await ClockCycles(ctx.clk, ctx.random.randint(5, 20))

        # Generate a new request
        addr = ctx.random.randint(0, 0xFFFFF) & (~0x3f)  # Align to 64B
        request = CoreRequest(address=addr)
        async with ctx.lock(core_requestor):
            await core_requestor.enqueue(
                request,
                wait_for=DriverEvent.POST_DRIVE,
            ).wait()
