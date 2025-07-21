from abc import ABC, abstractmethod
from typing import Callable

from forastero import BaseBench
from forastero.component import Component


class BaseBenchModule(ABC):
    @abstractmethod
    def on_init(self, target: BaseBench):
        ...


class BaseModularBench(BaseBench):
    _required_modules: list[BaseBenchModule]

    def __init_subclass__(cls, /, required_modules: list[BaseBenchModule] = [], **kwargs) -> None:
        super().__init_subclass__(**kwargs)

        if hasattr(cls, '_required_modules'):
            assert isinstance(cls._required_modules, list)
        else:
            cls._required_modules = []

        cls._required_modules.extend(required_modules)

    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)

        for module in self.__class__._required_modules:
            module.on_init(self)


class require_module:
    module: BaseBenchModule

    def __init__(self, module: BaseBenchModule | type[BaseBenchModule]):
        if isinstance(module, BaseBenchModule):
            self.module = module
        else:
            self.module = module()

    def __call__(self, cls: type[BaseModularBench]) -> type[BaseModularBench]:
        cls._required_modules.append(self.module)
        return cls


class require_component:
    name: str
    ty: type[Component]

    def __init__(self, name: str, ty: type[Component]):
        self.name = name
        self.ty = ty

    def __call__(self, fn: Callable) -> Callable:
        def wrapper(w_self, *args, **kwargs):
            assert hasattr(w_self, self.name), f"{self.name} not found"
            kwargs[self.name] = getattr(w_self, self.name)

            assert isinstance(kwargs[self.name], self.ty), f"{self.name} is not of type {self.ty}"
            return fn(w_self, *args, **kwargs)

        return wrapper

