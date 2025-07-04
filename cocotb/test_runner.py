import os
import warnings
from pathlib import Path

from cocotb.runner import get_runner


def test_icache_dos():
    sim = os.getenv('SIM', 'verilator')

    tb_path = Path(__file__).resolve().parent

    sources = [
        tb_path / 'icache_dos_replacement_snoopy.sv',
        tb_path / 'icache_dos_wrapper.sv',
    ]

    if sim != 'verilator':
        warnings.warn(f'Unsupported simulator [{sim}], passed arguments may be'
                      ' ignored or invalid')
    runner = get_runner(sim)
    runner.build(
        sources=sources,
        hdl_toplevel='icache_dos_wrapper',
        build_args=[
            '-F', str(tb_path.parent / 'filelist.f'),
            '--error-limit', '999',
            '-Wno-WIDTHEXPAND',
            '-Wno-UNOPTFLAT',
        ],
        waves=True,
    )

    runner.test(
        hdl_toplevel='icache_dos_wrapper',
        test_module='testbench',
        waves=True,
    )
