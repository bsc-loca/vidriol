import warnings
import pytest
import traceback

from . import impl, CocotbDUT


def pytest_configure(config: pytest.Config):
    config.addinivalue_line(
        'markers', 'cocotb_test_module(test_module): cocotb test, parameter indicates the python test module.'
    )


def pytest_addhooks(pluginmanager: pytest.PytestPluginManager):
    from . import newhooks

    pluginmanager.add_hookspecs(newhooks)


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

    if report.failed and isinstance(item.instance, CocotbDUT):
        try:
            report = impl.add_plugin_report_sections(report, item)
        except Exception as e:
            tb = traceback.format_exc()
            warnings.warn(f'Failed to add plugin report sections: {e}\n{tb}', RuntimeWarning)

    return report
