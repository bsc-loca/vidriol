import warnings
import pytest
import traceback

from . import impl
from .data import CocotbDUT


@pytest.hookimpl
def pytest_configure(config: pytest.Config):
    config.addinivalue_line(
        'markers', 'cocotb_test_module(test_module): cocotb test, parameter indicates the python test module.'
    )


@pytest.hookimpl
def pytest_addhooks(pluginmanager: pytest.PytestPluginManager):
    from . import newhooks

    pluginmanager.add_hookspecs(newhooks)


@pytest.hookimpl
def pytest_generate_tests(metafunc: pytest.Metafunc):
    if 'tb_test' in metafunc.fixturenames:
        test_names = impl.discover_tests_in_item(metafunc.definition)
        metafunc.parametrize(
            'tb_test', list(test_names),
            indirect=True,
            scope='function'
        )


@pytest.hookimpl(wrapper=True, tryfirst=True)
def pytest_runtest_makereport(item: pytest.Item, call: pytest.CallInfo[None]):
    report: pytest.TestReport = yield

    if not isinstance(item, pytest.Function):
        return report

    if report.failed and isinstance(item.instance, CocotbDUT):
        try:
            report = impl.add_plugin_report_sections(report, item)
        except Exception as e:
            tb = traceback.format_exc()
            warnings.warn(f'Failed to add plugin report sections: {e}\n{tb}', RuntimeWarning, stacklevel=2)

    return report
