from typing import Callable
from cocotb.handle import HierarchyObject
from forastero import BaseIO, IORole, io_suffix_style


class CoreIO(BaseIO):
    def __init__(
        self,
        dut: HierarchyObject,
        name: str | None,
        role: IORole = IORole.RESPONDER,
        io_style: Callable[[str | None, str, IORole, IORole], str] | None = io_suffix_style,
    ) -> None:
        super().__init__(
            dut=dut,
            name=name,
            role=role,
            init_sigs=[
                'dreq_valid',
                'dreq_kill',
                'dreq_flush',
                'dreq_xaddr',
            ],
            resp_sigs=[
                'drsp_ready',
                'drsp_valid',
                'drsp_data',
                'drsp_xaddr',
                'drsp_xcpt_valid',
                'drsp_xcpt_cause',
                'drsp_pma',
            ],
            io_style=io_style,
        )
