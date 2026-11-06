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
 * File                     : icache_pb_replace_unit.sv
 * Main author & maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
 * Original code            : Neiel Leyva
 * Contributors             : Víctor Jiménez
 * -----------------------------------------------------------------------------
 */

// Logical unit of the cache replacement.
// Valid bit invalidation and replacement strategy

module icache_pb_replace_unit 
import `ICACHE_PKG_NAME::*;
#(
    parameter int unsigned  P_ASSOCIATIVITY     = `ICACHE_PKG_NAME::ASSOCIATIVITY    ,
    parameter int unsigned  P_ASSOCIATIVITY_IDX = $clog2(P_ASSOCIATIVITY)           ,
    parameter type          p_nway_t            = logic[P_ASSOCIATIVITY-1:0]        ,
    parameter type          p_wayidx_t          = logic[P_ASSOCIATIVITY_IDX-1:0]
)(
    input  logic        clk_i               ,
    input  logic        rstn_i              ,
    input  logic        lfsr_valid_i        ,
    input  logic        cache_wr_ena_i      ,
    input  p_nway_t     way_valid_bits_i    ,
    output p_nway_t     data_way_req_o    
);

logic    lfsr_ena            ; 
logic    all_ways_valid      ;

p_nway_t   way_to_replace_oh ; // way to replace (onehot)
p_wayidx_t a_random_way        ;
p_wayidx_t an_invalid_way      ;
p_wayidx_t way_to_replace      ;

assign data_way_req_o = cache_wr_ena_i ? way_to_replace_oh : '0 ;

// Choose random replacement if all ways are valid
assign lfsr_ena = lfsr_valid_i & all_ways_valid;

// If all ways are valid we select a random way, otherwise, we select an invalid way.
assign way_to_replace = (all_ways_valid) ? a_random_way : an_invalid_way;

// translate to Onehot
always_comb begin
   way_to_replace_oh = '0;
   way_to_replace_oh[way_to_replace] = 1'b1; 
end

// generate a random way index
icache_lfsr #(
    .P_ASSOCIATIVITY    ( P_ASSOCIATIVITY       ),
    .P_ASSOCIATIVITY_IDX( P_ASSOCIATIVITY_IDX   ),
    .p_wayidx_t         ( p_wayidx_t            )
) lfsr (
    .clk_i          ( clk_i         ),
    .rstn_i         ( rstn_i        ),
    .enable_i       ( lfsr_ena & cache_wr_ena_i), // Can we use the cache_wr_ena_i as somehat of a "chip_selector"? 
    .way_sel_o      ( a_random_way  )
);

// find invalid cache line
icache_tzc #(
    .P_ARRAY_SIZE   ( P_ASSOCIATIVITY   ),
    .p_array_t      ( p_nway_t          ),
    .p_idx_t        ( p_wayidx_t        )
) tzc (
    .in_i           ( ~way_valid_bits_i  ),
    .sel_o          (  an_invalid_way     ),
    .empty_o        (  all_ways_valid    )
);

endmodule
