from typing import Callable
from cocotb.handle import HierarchyObject
from forastero import BaseIO, IORole, io_plain_style, io_suffix_style


class L2IO(BaseIO):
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
                'freq_valid',
                'freq_paddr',
                'freq_id',
                'freq_prefetch',
                'freq_nc_req',
            ],
            resp_sigs=[
                'frsp_valid',
                'frsp_data',
                'frsp_id',
                'frsp_noc_ack',
            ],
            io_style=io_style,
        )


class L2InvalidationsIO(BaseIO):
    def __init__(
        self,
        dut: HierarchyObject,
        name: str | None,
        role: IORole = IORole.RESPONDER,
        io_style: Callable[[str | None, str, IORole, IORole], str] | None = io_plain_style,
    ) -> None:
        super().__init__(
            dut=dut,
            name=name,
            role=role,
            init_sigs=[
                'valid',
                'paddr',
            ],
            resp_sigs=[],
            io_style=io_style,
        )