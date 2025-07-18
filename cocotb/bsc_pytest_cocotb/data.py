from dataclasses import dataclass
from pathlib import Path
import warnings

with warnings.catch_warnings():
    warnings.filterwarnings('ignore', 'Python runners .* experimental')
    from cocotb.runner import Simulator


@dataclass(frozen=True)
class DUTRecipe:
    hdl_toplevel: str
    sources: list[Path]
    build_args: list[str]

    def build(
        self,
        simulator: Simulator,
        waves: bool,
        build_dir: Path,
    ):
        simulator.build(
            hdl_toplevel=self.hdl_toplevel,
            sources=self.sources,
            build_args=self.build_args,
            waves=waves,
            build_dir=build_dir,
        )

    def __hash__(self):
        return hash((
            self.hdl_toplevel,
            tuple(self.sources),
            tuple(self.build_args),
        ))


@dataclass(frozen=True)
class DUT:
    simulator: Simulator
    recipe: DUTRecipe
    waves: bool
    build_dir: Path

    def __post_init__(self):
        self.recipe.build(
            simulator=self.simulator,
            waves=self.waves,
            build_dir=self.build_dir,
        )


@dataclass(frozen=True)
class Testbench:
    dut: DUT
    test_module: str


@dataclass(frozen=True)
class TestbenchTest:
    testbench: Testbench
    test_name: str

    def run(self, test_dir: Path):
        self.testbench.dut.simulator.test(
            build_dir=self.testbench.dut.build_dir,
            hdl_toplevel=self.testbench.dut.recipe.hdl_toplevel,
            test_module=self.testbench.test_module,
            testcase=self.test_name,
            waves=self.testbench.dut.waves,
            test_dir=test_dir,
            log_file=str(test_dir / 'cocotb.log'),
        )
