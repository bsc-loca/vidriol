from hashlib import sha1
import os
from pathlib import Path
from typing import Callable
import warnings
from cocotb.runner import Simulator, get_runner
import pytest

from ..data import DUTRecipe, DUT, Testbench, TestbenchTest
from .markers import CocotbDUT


@pytest.fixture(scope='session')
def test_runner() -> Simulator:
    sim = os.getenv('SIM', 'verilator')

    if sim != 'verilator':
        warnings.warn(f'Unsupported simulator [{sim}], passed arguments may be'
                      ' ignored or invalid')

    return get_runner(sim)


MakeDUT = Callable[[DUTRecipe, bool], DUT]


@pytest.fixture(scope='session')
def make_dut(
    pytestconfig: pytest.Config,
    test_runner: Simulator,
) -> MakeDUT:
    CACHE_PREFIX = f'bsc_pytest_cocotb/dut/{test_runner.__class__.__name__}'
    non_serializable_cache = dict()

    def _make_dut(
        recipe: DUTRecipe,
        waves: bool,
    ):
        id = sha1(f'{recipe}{waves}'.encode()).hexdigest()
        key = f'{CACHE_PREFIX}/{id}'

        if dut := non_serializable_cache.get(key, None):
            return dut

        build_dir = pytestconfig.cache.mkdir(key.replace('/', '__'))
        dut = DUT(test_runner, recipe, waves, build_dir)
        non_serializable_cache[key] = dut

        return dut

    return _make_dut


@pytest.fixture(scope='class')
def dut(request: pytest.FixtureRequest, make_dut: MakeDUT) -> DUT:
    assert isinstance(request.cls, type) and issubclass(request.cls, CocotbDUT)
    return make_dut(request.cls.recipe(), True)


MakeTB = Callable[[str], Testbench]


@pytest.fixture(scope='class')
def make_tb(dut: DUT) -> MakeTB:
    def _make_tb(test_module: str):
        return Testbench(dut, test_module)

    return _make_tb


@pytest.fixture(scope='function')
def tb(request: pytest.FixtureRequest, make_tb: MakeTB) -> Testbench:
    return make_tb(request.keywords['cocotb_test_module'].args[0])


MakeTBTest = Callable[[str], TestbenchTest]


@pytest.fixture(scope='function')
def make_tb_test(tb: Testbench) -> MakeTBTest:
    def _make_tb_test(test_name: str):
        return TestbenchTest(tb, test_name)

    return _make_tb_test


@pytest.fixture(scope='function')
def tb_test(request: pytest.FixtureRequest, make_tb_test: MakeTBTest) -> TestbenchTest:
    return make_tb_test(request.param)


@pytest.fixture(scope='function')
def run_tb_test(request: pytest.FixtureRequest, tb_test: TestbenchTest, tmp_path: Path) -> Callable:
    def _run_tb_test():
        tb_test.run(test_dir=tmp_path)

    return _run_tb_test
