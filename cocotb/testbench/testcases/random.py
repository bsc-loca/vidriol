from logging import Logger

from ..testbench import TestbenchWithModel


@TestbenchWithModel.testcase()
async def icache_randomised_test(tb: TestbenchWithModel, log: Logger):
    pass
