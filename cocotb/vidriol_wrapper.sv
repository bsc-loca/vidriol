/* -----------------------------------------------------------------------------
 * Copyright (c) 2025-2026 Barcelona Supercomputing Center (BSC)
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
 * Project    : Vidriol
 * File       : vidriol_wrapper.sv
 * Author     : Nara Díaz
 * Maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
 * -----------------------------------------------------------------------------
 */

module vidriol_wrapper
import `ICACHE_PKG_NAME::*;
(
    input  logic        clk_i,
    input  logic        rstn_i,

    // core interface
    input  logic        dreq_valid_i, // valid request
    input  logic        dreq_kill_i,  // in-fly request will be cancel
    input  logic        dreq_flush_i, // all cache lines will be invalidate
    input  logic [63:0] dreq_xaddr_i, // virtual address

    output logic        drsp_ready_o,  // icache is ready
    output logic        drsp_valid_o,  // signals a valid read
    output fetch_t      drsp_data_o,   // 2+ cycle out: tag
    output xaddr_t      drsp_xaddr_o,  // virtual address out
    output logic        drsp_xcpt_valid_o,  // exception occurred during fetch
    output XCPT_TYPE    drsp_xcpt_cause_o,
    output PMA_TYPE     drsp_pma_o,

    // mmu interface
    output logic        treq_valid_o, // address translation request
    output xaddr_t      treq_xaddr_o,

    input  logic        trsp_miss_i,
    input  logic        trsp_ptw_v_i,      // ptw response valid
    input  ppn_t        trsp_ppn_i,        // physical address in
    input  logic        trsp_xcpt_valid_i, // exception occurred during fetch
    input  XCPT_TYPE    trsp_xcpt_cause_i,
    input  PMA_TYPE     trsp_pma_i,

    // L2 interface
    output logic        freq_valid_o,      // valid request
    output paddr_t      freq_paddr_o,      // physical address
    output logic [63:0] freq_id_o,         // request id
    output logic        freq_prefetch_o,   // is a prefetch request
    output logic        freq_nc_req_o,

    input  logic        frsp_valid_i,    // Valid response
    input  cline_t      frsp_data_i,     // Full cache line
    input  logic[63:0]  frsp_id_i,       // response id
    input  logic        frsp_noc_ack_i,  //

    // L2 interface (invalidation)
    input  logic        frsp_inv_valid_i,
    input  paddr_t      frsp_inv_paddr_i,

    // Replacement snoopy interface
    output logic        replacement_valid_o [`ICACHE_PKG_NAME::ASSOCIATIVITY],
    output logic [63:0] replacement_addr_o  [`ICACHE_PKG_NAME::ASSOCIATIVITY]
);

dreq_t dreq;
drsp_t drsp;
trsp_t trsp;
treq_t treq;
frsp_t frsp;
freq_t freq;

vidriol_icache_top dut (
    .clk_i(clk_i),
    .rstn_i(rstn_i),
    // core interface
    .dreq_i(dreq),
    .dresp_o(drsp),
    // mmu interface
    .tresp_i(trsp),
    .treq_o(treq),
    // L2 interface
    .fresp_i(frsp),
    .freq_o(freq),
    .csr_degree_i('0),
    // PMU output
    .imiss_time_pmu_o(),
    .imiss_kill_pmu_o()
);

assign dreq.valid = dreq_valid_i;
assign dreq.kill  = dreq_kill_i;
assign dreq.flush = dreq_flush_i;
assign dreq.xaddr = dreq_xaddr_i;

assign drsp_ready_o      = drsp.ready;
assign drsp_valid_o      = drsp.valid;
assign drsp_data_o       = drsp.data;
assign drsp_xaddr_o      = drsp.xaddr;
assign drsp_xcpt_valid_o = drsp.xcpt_valid;
assign drsp_xcpt_cause_o = drsp.xcpt_cause;
assign drsp_pma_o        = drsp.pma;

assign treq_valid_o = treq.valid;
assign treq_xaddr_o = treq.xaddr;

assign trsp.miss       = trsp_miss_i;
assign trsp.ptw_v      = trsp_ptw_v_i;
assign trsp.ppn        = trsp_ppn_i;
assign trsp.xcpt_valid = trsp_xcpt_valid_i;
assign trsp.xcpt_cause = trsp_xcpt_cause_i;
assign trsp.pma        = trsp_pma_i;

assign freq_valid_o    = freq.valid;
assign freq_paddr_o    = freq.paddr;
assign freq_id_o       = freq.id;
assign freq_prefetch_o = freq.prefetch;
assign freq_nc_req_o   = freq.nc_req;

assign frsp.valid   = frsp_valid_i;
assign frsp.data    = frsp_data_i;
assign frsp.id      = 4'(frsp_id_i);
assign frsp.noc_ack = frsp_noc_ack_i;
assign frsp.inv.valid = frsp_inv_valid_i;
assign frsp.inv.paddr = frsp_inv_paddr_i;

vidriol_replacement_snoopy replacement_snoopy (
  .clk_i(clk_i),
  .rstn_i(rstn_i),
  .replacement_valid_o(replacement_valid_o),
  .replacement_addr_o(replacement_addr_o)
);

endmodule
