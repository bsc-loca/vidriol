/* -----------------------------------------------------------------------------
 * Copyright (c) 2026 Barcelona Supercomputing Center (BSC)
 * SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
 *
 * Licensed under the Solderpad Hardware License v 2.1 (the "License"); you may
 * not use this file except in compliance with the License, or, at your option,
 * the Apache License version 2.0. You may obtain a copy of the License at
 * https://solderpad.org/licenses/SHL-2.1/
 *
 * Unless required by applicable law or agreed to in writing, any work
 * distributed under the License is distributed on an "AS IS" BASIS, WITHOUT
 * WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied. See the
 * License for the specific language governing permissions and limitations
 * under the License.
 * -----------------------------------------------------------------------------
 * Project                  : Vidriol
 * File                     : tb_pkg.sv
 * Main author & maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
 * -----------------------------------------------------------------------------
 */

package riscv_pkg;
localparam int unsigned XLEN = 64;

// Same as Sargantana's riscv_pkg: sargantana_vidriol_pkg uses it as XCPT_TYPE
typedef enum logic[XLEN-1:0] {
    INSTR_ADDR_MISALIGNED   = 64'h00,
    INSTR_ACCESS_FAULT      = 64'h01,
    ILLEGAL_INSTR           = 64'h02,
    BREAKPOINT              = 64'h03,
    LD_ADDR_MISALIGNED      = 64'h04,
    LD_ACCESS_FAULT         = 64'h05,
    ST_AMO_ADDR_MISALIGNED  = 64'h06,
    ST_AMO_ACCESS_FAULT     = 64'h07,
    USER_ECALL              = 64'h08,
    SUPERVISOR_ECALL        = 64'h09,
    VIRTUALSUPERVISOR_ECALL = 64'h0A,
    ECALL_MMODE             = 64'h0B,
    INSTR_PAGE_FAULT        = 64'h0C,
    LD_PAGE_FAULT           = 64'h0D,
    ST_AMO_PAGE_FAULT       = 64'h0F,
    INSTR_GUEST_PAGE_FAULT  = 64'h14,
    LD_GUEST_PAGE_FAULT     = 64'h15,
    VIRTUAL_INSTRUCTION     = 64'h16,
    ST_GUEST_AMO_PAGE_FAULT = 64'h17,
    DEBUG_REQUEST           = 64'h18,
    NONE                    = 64'hFF
} exception_cause_t;
endpackage

package escher_riscv_pkg;
parameter type exception_code_et = logic[1:0];
endpackage

package escher_ctrl_pkg;
typedef struct {
  logic cacheable;
} physical_memory_attributes_t;
endpackage