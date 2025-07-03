from cocotb.triggers import ClockCycles, First, RisingEdge, Waitable
from forastero import BaseBench, DriverEvent, MonitorEvent

from .io.core import CoreIO, CoreRequestor, CoreMonitor, CoreRequest, CoreResponse
from .io.mmu import MmuIO
from .io.l2 import L2IO, RefillResponder, RefillMonitor, RefillRequest, RefillResponse, L2InvalidationsIO, InvalidationRequestor, InvalidationRequest

from .model import Model, FetchResult


class Testbench(BaseBench):
    core_io: CoreIO
    mmu_io: MmuIO
    l2_io: L2IO
    l2_invalidations_io: L2InvalidationsIO

    core_requestor: CoreRequestor
    core_monitor: CoreMonitor

    refill_responder: RefillResponder
    refill_monitor: RefillMonitor

    invalidation_requestor: InvalidationRequestor

    def __init__(self, dut):
        super().__init__(
            dut,
            clk=dut.clk_i,
            rst=dut.rstn_i, rst_active_high=False,
        )
        assert self.clk is not None
        assert self.rst is not None

        self.core_io = CoreIO(dut, None)
        self.mmu_io = MmuIO(dut, None)
        self.l2_io = L2IO(dut, None)
        self.l2_invalidations_io = L2InvalidationsIO(dut.frsp_inv_i, None)

        self.register(
            'core_requestor',
            CoreRequestor(self, self.core_io, self.clk, self.rst),
        )
        self.register(
            'core_monitor',
            CoreMonitor(self, self.core_io, self.clk, self.rst),
        )

        self.register(
            'refill_responder',
            RefillResponder(self, self.l2_io, self.clk, self.rst),
        )
        self.register(
            'refill_monitor',
            RefillMonitor(self, self.l2_io, self.clk, self.rst),
        )

        self.register(
            'invalidation_requestor',
            InvalidationRequestor(self, self.l2_invalidations_io, self.clk, self.rst),
        )


class TestbenchWithModel(Testbench):
    model: Model

    def __init__(self, dut):
        super().__init__(dut)

        self.model = Model(self.fork_log('model'))

        self.core_requestor.subscribe(DriverEvent.POST_DRIVE, self.handle_fetch_response)
        self.refill_monitor.subscribe(MonitorEvent.CAPTURE, self.handle_refill_request)
        self.invalidation_requestor.subscribe(DriverEvent.PRE_DRIVE, self.handle_invalidation_request)

    async def handle_fetch_response(self, driver: CoreRequestor, event: DriverEvent, request: CoreRequest):
        assert driver == self.core_requestor
        assert event == DriverEvent.POST_DRIVE

        await RisingEdge(self.clk)

        model_data, fetch_result = self.model.fetch(request.address)
        if fetch_result == FetchResult.Hit:
            class WaitableCapture(Waitable):
                async def _wait(_self):
                    return await self.core_monitor.wait_for(MonitorEvent.CAPTURE)

            response = await First(WaitableCapture(), RisingEdge(self.clk))
            assert isinstance(response, CoreResponse), 'Missmatch: Model predicted a hit, DUT missed'

        else:
            if fetch_result == FetchResult.MissWithFill:
                self.scoreboard.channels['refill_monitor'].push_reference(RefillRequest(address=request.address, non_cacheable=False))
            response = await self.core_monitor.wait_for(MonitorEvent.CAPTURE)
            model_data, model_hit = self.model.fetch(request.address)
            assert model_hit, 'Missmatch: DUT refilled before model'

        self.scoreboard.channels['core_monitor'].push_reference(CoreResponse(data=model_data))

    async def handle_refill_request(self, monitor: RefillMonitor, event: MonitorEvent, request: RefillRequest):
        assert monitor == self.refill_monitor
        assert event == MonitorEvent.CAPTURE

        # Wait random delay
        await ClockCycles(self.clk, self.random.randint(5, 20))

        # Respond
        data = self.random.randint(0, 0xffff)
        response = RefillResponse(id=request.id, data=data)
        await self.refill_responder.enqueue(
            response,
            wait_for=DriverEvent.PRE_DRIVE,
        ).wait()

        self.model.refill(int(request.address), data)

    def handle_invalidation_request(self, driver: InvalidationRequestor, event: DriverEvent, request: InvalidationRequest):
        assert driver == self.invalidation_requestor
        assert event == DriverEvent.PRE_DRIVE

        # Propagate to model
        self.model.invalidate(int(request.address))
