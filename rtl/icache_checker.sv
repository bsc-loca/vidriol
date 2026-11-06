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
 * File                     : icache_checker.sv
 * Main author & maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
 * Original code            : Neiel Leyva
 * Contributors             : Víctor Jiménez, Guillem Nieto
 * -----------------------------------------------------------------------------
 */

module icache_checker
import `ICACHE_PKG_NAME::*;
#(
    parameter int unsigned  P_BLOCKSIZE         = `ICACHE_PKG_NAME::BLOCK_SIZE   ,
    parameter int unsigned  P_FETCH_WIDTH       = `ICACHE_PKG_NAME::FETCH_WIDTH  ,
    parameter int unsigned  P_NUM_FETCHES       = (P_BLOCKSIZE*8)/P_FETCH_WIDTH ,
    parameter int unsigned  P_NUM_FETCHES_IDX   = $clog2(P_NUM_FETCHES)         ,
    parameter int unsigned  P_ASSOCIATIVITY     = `ICACHE_PKG_NAME::ASSOCIATIVITY,
    parameter int unsigned  P_ASSOCIATIVITY_IDX = $clog2(P_ASSOCIATIVITY)       ,
    parameter int unsigned  P_WAY_WIDTH         = `ICACHE_PKG_NAME::WAY_WIDTH    ,
    parameter int unsigned  P_TAG_WIDTH         = `ICACHE_PKG_NAME::TAG_WIDTH    ,
    parameter type          p_fetch_idx_t       = logic[P_NUM_FETCHES_IDX-1:0]  ,
    parameter type          p_tag_t             = logic[P_TAG_WIDTH-1:0]        ,
    parameter type          p_nway_t            = logic[P_ASSOCIATIVITY-1:0]    ,
    parameter type          p_rdtagport_t       = logic[P_ASSOCIATIVITY-1:0][P_TAG_WIDTH-1:0],
    parameter type          p_rdclineport_t     = logic[P_ASSOCIATIVITY-1:0][P_WAY_WIDTH-1:0],
    parameter type          p_cline_t           = logic[P_WAY_WIDTH-1:0]        ,
    parameter type          p_wayidx_t          = logic[P_ASSOCIATIVITY_IDX-1:0],
    parameter type          p_fetch_t           = logic[P_FETCH_WIDTH-1:0]
)
(
    input  p_tag_t              tag_i            , 
    input  p_nway_t             val_bit_i        ,
    input  p_rdtagport_t        rd_tag_i         ,
    input  p_rdclineport_t      rd_data_i        ,
    input  p_cline_t            bypass_data_i    ,
    input  p_fetch_idx_t        fetch_idx_i      ,
    input  logic                tlb_miss_active_i, //added to impelment 2cycle invalidation
    input  logic                req_valid_i     ,
    input  logic                bypass_enable_i ,
    output logic                hit_o           ,  
    output p_fetch_t            data_o          ,
    output p_wayidx_t           way_idx_o // added from lru
);

p_wayidx_t  idx          ;
p_nway_t    cline_hit    ;  
p_fetch_t   rd_data_sel  ;
p_fetch_t   bp_data_sel  ;

// Parametric fetch size.
p_cline_t rd_sel_cline, rd_masked_cline;
p_cline_t bp_sel_cline, bp_masked_cline;

logic element_enable[P_NUM_FETCHES-1:0];


// tag comparison - mux to avoid Xs propagation
for (genvar i = 0; i < P_ASSOCIATIVITY; i++) begin:hit_sel 
    assign cline_hit[i] = (val_bit_i[i]) ? (rd_tag_i[i] == tag_i) : '0 ;
end

// find valid cache line
icache_tzc_idx #(
    .P_ASSOCIATIVITY     ( P_ASSOCIATIVITY     ) ,
    .P_ASSOCIATIVITY_IDX ( P_ASSOCIATIVITY_IDX ) ,
    .p_nway_t            ( p_nway_t            ) ,
    .p_wayidx_t          ( p_wayidx_t          )
) tzc_idx (
    .in_i  ( cline_hit ),
    .way_o ( idx       )
);

// hit in a cache line or line delivered
assign hit_o  = tlb_miss_active_i ? 1'b0 : |cline_hit;
 
assign rd_sel_cline = rd_data_i[idx];
assign bp_sel_cline = bypass_data_i;

// assign rd_data_sel = fetch_idx_i[1]? (fetch_idx_i[0] ? rd_data_i[idx][511:384] : rd_data_i[idx][383:256]) : (fetch_idx_i[0] ? rd_data_i[idx][255:128] : rd_data_i[idx][127:0]) ;
// assign bp_data_sel = fetch_idx_i[1]? (fetch_idx_i[0] ? bypass_data_i[511:384]  : bypass_data_i[383:256])  : (fetch_idx_i[0] ? bypass_data_i[255:128]  : bypass_data_i[127:0])  ;

//This parametric fix works in simulation but it is likely unsynthesizable
// assign rd_data_sel = {rd_data_i[idx] >> (fetch_idx_i * P_FETCH_WIDTH)}[P_FETCH_WIDTH-1:0];
// assign bp_data_sel = {bypass_data_i  >> (fetch_idx_i * P_FETCH_WIDTH)}[P_FETCH_WIDTH-1:0];


// localparam P_NUM_FETCHES = (BLOCK_SIZE*8)/P_FETCH_WIDTH;
// cline_t rd_sel_cline, rd_masked_cline;
// cline_t bp_sel_cline, bp_masked_cline;
// assign rd_sel_cline = rd_data_i[idx];
// assign bp_sel_cline = bypass_data_i;
// logic element_enable[P_NUM_FETCHES-1:0];
// for (genvar i = 0; i < P_NUM_FETCHES; i = i + 1) begin
//     assign element_enable[i] = unsigned'(fetch_idx_i) == unsigned'(i);
//     assign rd_masked_cline[P_FETCH_WIDTH*i+:P_FETCH_WIDTH] = rd_sel_cline[P_FETCH_WIDTH*i+:P_FETCH_WIDTH] & {P_FETCH_WIDTH{element_enable[i]}};
//     assign bp_masked_cline[P_FETCH_WIDTH*i+:P_FETCH_WIDTH] = bp_sel_cline[P_FETCH_WIDTH*i+:P_FETCH_WIDTH] & {P_FETCH_WIDTH{element_enable[i]}};
// end
// always_comb begin
//     rd_data_sel = '0;
//     bp_data_sel = '0;
//     for (int unsigned i = 0; i < P_NUM_FETCHES; i = i + 1) begin
//         rd_data_sel |= rd_masked_cline[P_FETCH_WIDTH*i+:P_FETCH_WIDTH];
//         bp_data_sel |= bp_masked_cline[P_FETCH_WIDTH*i+:P_FETCH_WIDTH];
//     end
// end

logic[P_NUM_FETCHES-1:0][P_FETCH_WIDTH-1:0] rd_sel,bp_sel;
for(genvar i = 0; i < P_NUM_FETCHES; i++) begin
    assign rd_sel[i] = rd_data_i[idx][P_FETCH_WIDTH*i+:P_FETCH_WIDTH];
    assign bp_sel[i] = bypass_data_i[P_FETCH_WIDTH*i+:P_FETCH_WIDTH];
end
assign rd_data_sel = rd_sel[fetch_idx_i];
assign bp_data_sel = bp_sel[fetch_idx_i];

// Mux to avoid Xs propagation
assign data_o = (hit_o & req_valid_i) ? rd_data_sel : bypass_enable_i ? bp_data_sel : '0 ;

assign way_idx_o = idx;
                                 
endmodule
