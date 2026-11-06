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
 * Project                  : Vidriol
 * File                     : icache_plru_unit.sv
 * Main author & maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
 * Original code            : Guillem Nieto
 * Contributors             : Golnaz Korkian
 * -----------------------------------------------------------------------------
 */

module icache_plru_unit 
import `ICACHE_PKG_NAME::*;
#(
    parameter int unsigned P_NWAYS    = 1,
    parameter int unsigned P_WDEPTH   = 1,
    parameter type         p_array_t  = logic[P_NWAYS-1:0],
    parameter type         p_setidx_t = logic[P_WDEPTH-1:0],
    parameter type         p_wayidx_t = logic[P_NWAYS-1:0]
)(
    input  logic      clk_i,
    input  logic      rstn_i,
    input  logic      flush_i,
    input  logic      lru_enable_i,
    input  logic      replace_i,
    input  logic      update_i,
    input  logic      invalidation_i,
    input  p_array_t  way_valid_bits_i,
    input  p_array_t  inv_valid_bits_i,
    input  p_setidx_t addr_i,
    input  p_setidx_t set_idx_i,
    input  p_setidx_t inv_idx_i,
    input  p_wayidx_t rep_way_i,
    input  p_wayidx_t upd_way_i,
    input  p_wayidx_t inv_way_i,
    output p_wayidx_t lru_way_o                   
);

typedef logic [P_NWAYS-1:0][$clog2(P_NWAYS)-1:0] access_order_t; // structure to save the access order of one way

logic [P_WDEPTH-1:0] valid; // valid signals for aot_regs
// ACCESS ORDER TABLE
access_order_t [P_WDEPTH-1:0] aot_d;
access_order_t [P_WDEPTH-1:0] aot_q;

p_wayidx_t lru_way;

//------------------------
// pLRU VALUES REGS
//------------------------

for (genvar i=0; i < P_WDEPTH; ++i) begin
    for (genvar j=0; j < P_NWAYS; ++j) begin
        reg_ff_sr #(logic [$clog2(P_NWAYS)-1:0]) aot_reg (.clk(clk_i), .rstn(rstn_i), .s(valid[i]), .r(flush_i), .d(aot_d[i][j]), .q(aot_q[i][j]));
    end
end

//------------------------
// pLRU WAY SELECT
//------------------------

always_comb
begin : select_lru_way
    lru_way = '0;
    if (lru_enable_i) begin
        for (int unsigned i = 0; i < P_NWAYS; ++i) begin
            if (aot_q[addr_i][i] == (P_NWAYS-1)) begin
                lru_way = p_wayidx_t'(i);
                break;
            end
        end
    end
end

assign lru_way_o = lru_way;

//------------------------
// pLRU VALUES UPDATE
//------------------------

always_comb
begin : update_lru_values
    valid = '0;
    aot_d = aot_q;

    // With two-cycle invalidations, an invalidation (2nd cycle) and a fill (replace) can update the
    // LRU in the same cycle: both are applied, the invalidation first and the replace on top of it.

    // When invalidating a cache-block, adjust other values.
    // Skipped when the fill replaces that same way of that same set: the fill supersedes the invalidation.
    if (invalidation_i && !(replace_i && (inv_idx_i == set_idx_i) && (inv_way_i == rep_way_i))) begin
        valid[inv_idx_i] = 1;
        for (int i = 0; i < P_NWAYS; ++i) begin
           if ((i != inv_way_i) & inv_valid_bits_i[i] & (aot_q[inv_idx_i][i] > aot_q[inv_idx_i][inv_way_i]))
                aot_d[inv_idx_i][i] = aot_q[inv_idx_i][i] - 1;
        end
    end

    // When replacing a cache-block, replaced block value = 0 and +1 to all other values.
    // Built on aot_d, so a same-set invalidation in the same cycle is taken into account.
    if (replace_i) begin
        valid[set_idx_i] = 1;
        for (int i = 0; i < P_NWAYS; ++i) begin
              if (((i & ((1 << $clog2(P_NWAYS)) - 1)) != rep_way_i) & way_valid_bits_i[i])
                aot_d[set_idx_i][i] = aot_d[set_idx_i][i] + 1;
        end
        aot_d[set_idx_i][rep_way_i] = 0;
    end
    // When accessing a cache-block, accessed block value = 0 and adjust other values
    // (lowest priority, as before: only without an invalidation or a replace)
    else if (update_i && !invalidation_i) begin
        aot_d[set_idx_i][upd_way_i] = 0;
        valid[set_idx_i] = 1;
        for (int i = 0; i < P_NWAYS; ++i) begin
             if ((i != upd_way_i) & way_valid_bits_i[i] & (aot_q[set_idx_i][i] < aot_q[set_idx_i][upd_way_i]))
                aot_d[set_idx_i][i] = aot_q[set_idx_i][i] + 1;
        end
    end
end

endmodule
