from typing import Callable
from cocotb.handle import HierarchyObject
from forastero import BaseIO, IORole, io_suffix_style


class MmuIO(BaseIO):
    def __init__(
        self,
        dut: HierarchyObject,
        name: str | None,
        role: IORole = IORole.INITIATOR,
        io_style: Callable[[str | None, str, IORole, IORole], str] | None = io_suffix_style,
    ) -> None:
        super().__init__(
            dut=dut,
            name=name,
            role=role,
            init_sigs=[
                'treq_valid',
                'treq_xaddr',
            ],
            resp_sigs=[
                'trsp_miss',
                'trsp_ptw_v',
                'trsp_ppn',
                'trsp_xcpt_valid',
                'trsp_xcpt_cause',
                'trsp_pma',
            ],
            io_style=io_style,
        )
