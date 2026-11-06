/* -----------------------------------------------------------------------------
 * Copyright (c) 2021-2026 Barcelona Supercomputing Center (BSC)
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
 * File                     : icache_replace_unit.sv
 * Main author & maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
 * Original code            : Neiel Leyva
 * Contributors             : Víctor Jiménez, Guillem Nieto
 * -----------------------------------------------------------------------------
 */

// Logical unit of the cache replacement.
// Valid bit invalidation and replacement strategy

module icache_replace_unit 
// import `ICACHE_PKG_NAME::*;
#(
    parameter int unsigned  P_ASSOCIATIVITY     = `ICACHE_PKG_NAME::ASSOCIATIVITY    ,
    parameter int unsigned  P_ASSOCIATIVITY_IDX = $clog2(P_ASSOCIATIVITY)           ,
    parameter int unsigned  P_WAY_DEPTH         = 0                                 ,
    parameter type          p_nway_t            = logic[P_ASSOCIATIVITY-1:0]        ,
    parameter type          p_wayidx_t          = logic[P_ASSOCIATIVITY_IDX-1:0]    ,
    parameter type          p_idx_t             = logic
)(
    input  logic      clk_i               ,
    input  logic      rstn_i              ,
    input  logic      flush_i             ,
    input  logic      cache_wr_ena_i      ,
    input  p_nway_t   way_valid_bits_i    ,  
    `ifdef ICACHE_RAND_REP
    input  logic      lfsr_valid_i        ,
    `else
    input  p_idx_t    addr_i              ,
    input  p_nway_t   lru_way_valid_bits_i, 
    input  p_idx_t    set_idx_i           ,
    input  p_idx_t    lru_inv_idx_i       ,
    input  p_wayidx_t way_idx_i           ,
    input  p_wayidx_t lru_inv_way_idx_i   ,
    input  logic      lru_replace_i       ,
    input  logic      lru_update_i        ,
    input  logic      lru_inv_valid_i     ,
    input  p_nway_t   lru_inv_valid_bits_i, 
    `endif
    output p_nway_t   data_way_req_o    
);

logic all_ways_valid;
p_nway_t   way_to_replace_q_oh ; // way to replace (onehot)
p_wayidx_t a_invalid_way       ;
p_wayidx_t way_to_replace      ;
`ifdef ICACHE_RAND_REP
logic lfsr_enable;
p_wayidx_t random_way          ;
`else
p_wayidx_t plru_way             ;
`endif

assign data_way_req_o = cache_wr_ena_i ? way_to_replace_q_oh : '0 ;

`ifdef ICACHE_RAND_REP
// Choose random replacement if all ways are valid
assign lfsr_enable = lfsr_valid_i & all_ways_valid;

// If all ways are valid we select a random way, otherwise, we select an invalid way.
assign way_to_replace = (all_ways_valid) ? random_way : a_invalid_way;
`else
// If all ways are valid we select pLRU way, otherwise, we select an invalid way.
assign way_to_replace = (all_ways_valid) ? plru_way : a_invalid_way;
`endif

// translate to Onehot
always_comb begin
   way_to_replace_q_oh = '0;
   way_to_replace_q_oh[way_to_replace] = 1'b1; 
end

`ifdef ICACHE_RAND_REP
// generate a random way index
icache_lfsr #(
    .P_ASSOCIATIVITY    ( P_ASSOCIATIVITY       ),
    .P_ASSOCIATIVITY_IDX( P_ASSOCIATIVITY_IDX   ),
    .p_wayidx_t         ( p_wayidx_t            )
) lfsr (
    .clk_i          ( clk_i         ),
    .rstn_i         ( rstn_i        ),
    .enable_i       ( lfsr_ena      ),
    .way_sel_o      ( a_random_way  )
);
`else
// find pLRU way + update pLRU values
icache_plru_unit #(
    .P_NWAYS               ( P_ASSOCIATIVITY ),
    .P_WDEPTH              ( P_WAY_DEPTH     ),
    .p_array_t             ( p_nway_t        ),
    .p_setidx_t            ( p_idx_t         ),
    .p_wayidx_t            ( p_wayidx_t      )
) lru_unit (
    .clk_i            ( clk_i                ),
    .rstn_i           ( rstn_i               ),
    .flush_i          ( flush_i              ),
    .lru_enable_i     ( all_ways_valid       ),
    .replace_i        ( lru_replace_i        ),
    .update_i         ( lru_update_i         ),
    .invalidation_i   ( lru_inv_valid_i      ),
    .way_valid_bits_i ( lru_way_valid_bits_i ),
    .inv_valid_bits_i ( lru_inv_valid_bits_i ),
    .addr_i           ( addr_i               ),
    .set_idx_i        ( set_idx_i            ),
    .inv_idx_i        ( lru_inv_idx_i        ),
    .rep_way_i        ( way_to_replace       ),
    .upd_way_i        ( way_idx_i            ),
    .inv_way_i        ( lru_inv_way_idx_i    ),
    .lru_way_o        ( plru_way              )
);
`endif

// find invalid cache line
icache_tzc #(
    .P_ARRAY_SIZE   ( P_ASSOCIATIVITY   ),
    .p_array_t      ( p_nway_t          ),
    .p_idx_t        ( p_wayidx_t        )
) tzc (
    .in_i           ( ~way_valid_bits_i  ),
    .sel_o          (  a_invalid_way     ),
    .empty_o        (  all_ways_valid    )
);

endmodule
