import cocotb_tools.runner
import multiprocessing
from pathlib import Path
from typing import Callable
import pytest

from bsc_pytest_cocotb.plugin import CocotbDUT, DUTRecipe

pytest_plugins = 'bsc_pytest_cocotb.plugin'

# Ensure cocotb uses all available CPU cores for parallel builds
cocotb_tools.runner.MAX_PARALLEL_BUILD_JOBS = multiprocessing.cpu_count()

class TestDutICacheDos(CocotbDUT):
    tb_path = Path(__file__).resolve().parent

    @classmethod
    def recipe(cls) -> DUTRecipe:
        return DUTRecipe(
            hdl_toplevel='icache_dos_wrapper',
            sources=[
                cls.tb_path / 'icache_dos_replacement_snoopy.sv',
                cls.tb_path / 'icache_dos_wrapper.sv',
            ],
            build_args=[
                '-F', str(cls.tb_path / 'filelist.f'),
                '--error-limit', '999',
                '-Wno-WIDTHEXPAND',
                '-Wno-UNOPTFLAT',
            ],
        )

    @pytest.mark.cocotb_test_module('testbench')
    def test(self, run_tb_test: Callable, monkeypatch: pytest.MonkeyPatch):
        with monkeypatch.context() as ctx:
            ctx.setenv('TEST_PARAMS', str(self.tb_path / 'params.json'))

            run_tb_test()

class TestDutICacheDosTwoCycleInvalidation(TestDutICacheDos):
    @classmethod
    def recipe(cls) -> DUTRecipe:
        recipe = super().recipe()
        recipe.defines['TWO_CYCLE_INV_ENABLE'] = True
        return recipe

