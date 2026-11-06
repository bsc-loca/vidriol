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
# File       : model.py
# Author     : Nara Díaz
# Maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
# -----------------------------------------------------------------------------

from abc import ABC, abstractmethod
from collections.abc import Iterator
from dataclasses import KW_ONLY, dataclass
from enum import Enum, auto
from random import Random
from typing import Generic, Optional, Sequence, TypeVar

from cocotb.handle import LogicObject
from cocotb.triggers import ClockCycles
from forastero import BaseBench, BaseDriver, BaseMonitor, BaseTransaction, DriverEvent, MonitorEvent
from forastero.component import Component

from .module import BaseBenchModule, BaseModularBench, require_module


@dataclass
class ModelStimulus:
    source_name: str
    transaction: 'BaseTransaction | ModelEventData'


@dataclass
class ModelAction:
    driver_name: Optional[str] = None
    transaction: Optional[BaseTransaction] = None
    _: KW_ONLY
    after_cycles: int = 0
    wait_for: DriverEvent = DriverEvent.ENQUEUE


@dataclass
class ModelScoreboardReference:
    monitor_name: str
    transaction: BaseTransaction
    _: KW_ONLY
    after_cycles: int = 0


ComponentStimulus = tuple[str, type[BaseDriver | BaseMonitor]]
ModelModuleStimulus = tuple[str, type['BaseModel']]


class BaseModel(ABC):
    module: 'ModelModule'
    clk: LogicObject
    random: Random

    bench: BaseModularBench

    def seed(self, random: Random):
        self.random = Random(random.random())

    @property
    @abstractmethod
    def required_stimuli(self) -> Sequence[ComponentStimulus | ModelModuleStimulus]:
        ...

    @abstractmethod
    def handle(self, stimulus: ModelStimulus) -> Iterator[ModelAction | ModelScoreboardReference]:
        ...


class ModelEvent(Enum):
    PRE_ACTION = auto()
    POST_ACTION = auto()


@dataclass
class ModelEventData:
    stimulus: ModelStimulus
    action: ModelAction


ModelT = TypeVar('ModelT', bound=BaseModel)


class ModelModule(BaseBenchModule, Generic[ModelT]):
    model: ModelT
    target: BaseBench

    def __init__(self, model: ModelT | type[ModelT]):
        super().__init__()

        if isinstance(model, BaseModel):
            self.model = model
        else:
            self.model = model()

        self.model.module = self

    def on_init(self, target: BaseModularBench):
        self.model.bench = target
        self.model.clk = target.clk
        self.model.seed(self.random)

        self.target = target

        for stimulus in self.model.required_stimuli:
            name, ty = stimulus

            if issubclass(ty, BaseMonitor | BaseDriver):
                assert hasattr(target, name), f"missing required stimulus '{name}'"
                component = getattr(target, name)
                assert isinstance(component, ty), f"incorrect type for stimulus '{name}'"

                if isinstance(component, BaseMonitor):
                    component.subscribe(MonitorEvent.CAPTURE, self.handle_component)
                elif isinstance(component, BaseDriver):
                    component.subscribe(DriverEvent.POST_DRIVE, self.handle_component)
            else:
                for module in target._required_modules:
                    if isinstance(module, ModelModule) and isinstance(module.model, ty):
                        module.subscribe(ModelEvent.POST_ACTION, self.handle_model)
                        break

    async def handle_component(self, component: Component, event: Enum, transaction: BaseTransaction):
        assert component.name in [x[0] for x in self.model.required_stimuli]
        assert (
            isinstance(component, BaseMonitor) and event == MonitorEvent.CAPTURE
        ) or (
            isinstance(component, BaseDriver) and event == DriverEvent.POST_DRIVE
        )

        stimulus = ModelStimulus(component.name, transaction)
        await self.run_model_actions(stimulus)

    async def handle_model(self, module: 'ModelModule', event: ModelEvent, data: ModelEventData):
        stimulus = filter(lambda x: isinstance(module.model, x[1]), self.model.required_stimuli)
        stimulus = next(stimulus)

        stimulus = ModelStimulus(stimulus[0], data)
        await self.run_model_actions(stimulus)

    async def run_model_actions(self, stimulus: ModelStimulus):
        for action in self.model.handle(stimulus):
            if isinstance(action, ModelAction):
                self.publish(ModelEvent.PRE_ACTION, ModelEventData(stimulus, action))

            if action.after_cycles:
                await ClockCycles(self.target.clk, action.after_cycles)

            if isinstance(action, ModelScoreboardReference):
                self.target.scoreboard.channels[action.monitor_name].push_reference(action.transaction)
                continue

            if action.driver_name is not None and action.transaction is not None:
                assert hasattr(self.target, action.driver_name), f"missing required driver '{action.driver_name}'"
                driver = getattr(self.target, action.driver_name)
                assert isinstance(driver, BaseDriver), f"unsupported driver type '{type(driver)}'"

                await driver.enqueue(action.transaction, wait_for=action.wait_for).wait()

            self.publish(ModelEvent.POST_ACTION, ModelEventData(stimulus, action))


def require_model(model: ModelT | type[ModelT]) -> require_module[ModelModule[ModelT]]:
    return require_module(ModelModule(model))
