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
# File       : io.py
# Author     : Nara Díaz
# Maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
# -----------------------------------------------------------------------------

from typing import Callable
from cocotb.handle import HierarchyObject
from forastero import BaseIO, IORole, io_suffix_style


class L2IO(BaseIO):
    def __init__(
        self,
        dut: HierarchyObject,
        name: str | None,
        role: IORole = IORole.INITIATOR,
        io_style: Callable[[str | None, str, IORole, IORole], str] | None = io_suffix_style,
    ) -> None:
        super().__init__(
            dut=dut,
            name=name,
            role=role,
            init_sigs=[
                'freq_valid',
                'freq_paddr',
                'freq_id',
                'freq_prefetch',
                'freq_nc_req',
            ],
            resp_sigs=[
                'frsp_valid',
                'frsp_data',
                'frsp_id',
                'frsp_noc_ack',
                'frsp_inv_valid',
                'frsp_inv_paddr',
            ],
            io_style=io_style,
        )
