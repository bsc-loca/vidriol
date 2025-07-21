from cocotb.triggers import ClockCycles, RisingEdge
from forastero import BaseBench, DriverEvent, MonitorEvent

from .io.core import CoreIO, CoreRequestor, CoreMonitor, CoreRequest, CoreResponse
from .io.mmu import MmuIO
from .io.l2 import L2IO, RefillMonitor, RefillRequest, RefillResponse, L2ToHPICDriver, L2ToHPICTransaction
from .io.replacement_snoopy import ReplacementSnoopyIO, ReplacementSnoopyMonitor, Replacement

from .model import Model, FetchResult


class Testbench(BaseBench):
    core_io: CoreIO
    mmu_io: MmuIO
    l2_io: L2IO
    replacement_snoopy_io: ReplacementSnoopyIO

    core_requestor: CoreRequestor
    core_monitor: CoreMonitor

    l2_to_hpic_driver: L2ToHPICDriver
    refill_monitor: RefillMonitor

    replacement_snoopy_monitor: ReplacementSnoopyMonitor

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
        self.replacement_snoopy_io = ReplacementSnoopyIO(dut, 'replacement')

        self.register(
            'core_requestor',
            CoreRequestor(self, self.core_io, self.clk, self.rst),
        )
        self.register(
            'core_monitor',
            CoreMonitor(self, self.core_io, self.clk, self.rst),
        )

        self.register(
            'l2_to_hpic_driver',
            L2ToHPICDriver(self, self.l2_io, self.clk, self.rst),
        )
        self.register(
            'refill_monitor',
            RefillMonitor(self, self.l2_io, self.clk, self.rst),
        )

        self.register(
            'replacement_snoopy_monitor',
            ReplacementSnoopyMonitor(self, self.replacement_snoopy_io, self.clk, self.rst),
            scoreboard=False,
        )


class TestbenchWithModel(Testbench):
    model: Model

    def __init__(self, dut):
        super().__init__(dut)

        self.model = Model(self.fork_log('model'))

        self.core_requestor.subscribe(DriverEvent.POST_DRIVE, self.handle_fetch_response)
        self.refill_monitor.subscribe(MonitorEvent.CAPTURE, self.handle_refill_request)
        self.l2_to_hpic_driver.subscribe(DriverEvent.POST_DRIVE, self.handle_invalidation_request)
        self.replacement_snoopy_monitor.subscribe(MonitorEvent.CAPTURE, self.handle_replacement)

    async def handle_fetch_response(self, driver: CoreRequestor, event: DriverEvent, request: CoreRequest):
        assert driver == self.core_requestor
        assert event == DriverEvent.POST_DRIVE

        await RisingEdge(self.clk)

        model_data, fetch_result = self.model.fetch(request.address)
        if fetch_result != FetchResult.Hit:
            if fetch_result == FetchResult.MissWithFill:
                self.scoreboard.channels['refill_monitor'].push_reference(RefillRequest(address=request.address, non_cacheable=False))

            await self.core_monitor.wait_for(MonitorEvent.CAPTURE)
            model_data, model_hit = self.model.fetch(request.address)
            assert model_hit, f'Missmatch: DUT refilled {hex(request.address)} before model'

        self.scoreboard.channels['core_monitor'].push_reference(CoreResponse(address=request.address, data=model_data))

    async def handle_refill_request(self, monitor: RefillMonitor, event: MonitorEvent, request: RefillRequest):
        assert monitor == self.refill_monitor
        assert event == MonitorEvent.CAPTURE

        # Wait random delay
        await ClockCycles(self.clk, self.random.randint(5, 20))

        # Respond
        data = self.random.randint(0, 0xffff)
        response = RefillResponse(id=request.id, data=data)
        await self.l2_to_hpic_driver.enqueue(
            L2ToHPICTransaction(refill_response=response),
            wait_for=DriverEvent.PRE_DRIVE,
        ).wait()

        self.model.refill(int(request.address), data)

    def handle_invalidation_request(self, driver: L2ToHPICDriver, event: DriverEvent, transaction: L2ToHPICTransaction):
        assert driver == self.l2_to_hpic_driver
        assert event == DriverEvent.POST_DRIVE

        if transaction.invalidation_request is not None:
            # Propagate to model
            self.model.invalidate(transaction.invalidation_request.address)

    def handle_replacement(self, monitor: ReplacementSnoopyMonitor, event: MonitorEvent, replacement: Replacement):
        assert monitor == self.replacement_snoopy_monitor
        assert event == MonitorEvent.CAPTURE

        # Propagate to model
        self.model.replace(replacement.address)
