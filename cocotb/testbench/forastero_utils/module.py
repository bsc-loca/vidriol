# -----------------------------------------------------------------------------
# Copyright (c) 2025-2026 Barcelona Supercomputing Center (BSC)
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
#
# Licensed under the Solderpad Hardware License v 2.1 (the "License"); you may
# not use this file except in compliance with the License, or, at your option,
# the Apache License version 2.0. You may obtain a copy of the License at
# https://solderpad.org/licenses/SHL-2.1/
#
# Unless required by applicable law or agreed to in writing, any work
# distributed under the License is distributed on an "AS IS" BASIS, WITHOUT
# WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied. See the
# License for the specific language governing permissions and limitations
# under the License.
# -----------------------------------------------------------------------------
# Project    : Vidriol
# File       : module.py
# Author     : Nara Díaz
# Maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
# -----------------------------------------------------------------------------

from abc import ABC, abstractmethod
from random import Random
from typing import Callable, Generic, Optional, TypeVar

from forastero import BaseBench
from forastero.component import Component
from forastero.event import EventEmitter


class BaseBenchModule(ABC, EventEmitter):
    random: Random

    def seed(self, random: Random):
        self.random = Random(random.random())

    @abstractmethod
    def on_init(self, target: 'BaseModularBench'):
        ...


class BaseModularBench(BaseBench):
    _required_modules: list[BaseBenchModule]

    def __init_subclass__(cls, /, required_modules: Optional[list[BaseBenchModule]] = None, **kwargs) -> None:
        if required_modules is None:
            required_modules = []
        super().__init_subclass__(**kwargs)

        if hasattr(cls, '_required_modules'):
            assert isinstance(cls._required_modules, list)
        else:
            cls._required_modules = []

        cls._required_modules.extend(required_modules)

    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)

        for module in self.__class__._required_modules:
            module.seed(self.random)
            module.on_init(self)


BenchModuleT = TypeVar('BenchModuleT', bound=BaseBenchModule)


class require_module(Generic[BenchModuleT]):
    module: BenchModuleT

    def __init__(self, module: BenchModuleT | type[BenchModuleT]):
        if isinstance(module, BaseBenchModule):
            self.module = module
        else:
            self.module = module()

    def __call__(self, cls: type[BaseModularBench]) -> type[BaseModularBench]:
        cls._required_modules.append(self.module)
        return cls


class require_module_ref(Generic[BenchModuleT]):
    name: str
    ty: type[BenchModuleT]
    filter: Callable[[BenchModuleT], bool]

    def __init__(
            self,
            name: str,
            ty: type[BenchModuleT],
            filter: Callable[[BenchModuleT], bool] = lambda _: True
    ):
        self.name = name
        self.ty = ty
        self.filter = filter

    def __call__(self, fn: Callable) -> Callable:
        def wrapper(w_self, target: BaseModularBench, *args, **kwargs):
            module: Optional[BenchModuleT] = None
            for candidate in target._required_modules:
                if isinstance(candidate, self.ty) and self.filter(candidate):
                    module = candidate
                    break

            assert module is not None, f"{self.ty.__name__} not found in testbench modules"
            kwargs[self.name] = module
            return fn(w_self, target, *args, **kwargs)

        return wrapper


class require_component:
    name: str
    ty: type[Component]

    def __init__(self, name: str, ty: type[Component]):
        self.name = name
        self.ty = ty

    def __call__(self, fn: Callable) -> Callable:
        def wrapper(w_self, target: BaseBench, *args, **kwargs):
            assert hasattr(target, self.name), f"{self.name} not found in testbench"
            kwargs[self.name] = getattr(target, self.name)

            assert isinstance(kwargs[self.name], self.ty), f"{self.name} is not of type {self.ty}"
            return fn(w_self, target, *args, **kwargs)

        return wrapper

