/* -----------------------------------------------
 * Project Name   : DRAC
 * File           : icache_checker.sv
 * Organization   : Barcelona Supercomputing Center
 * Author(s)      : Neiel I. Leyva Santes. 
 * Email(s)       : neiel.leyva@bsc.es
 * References     : 
 * -----------------------------------------------
 * Revision History
 *  Revision   | Author    | Commit | Description
 *  ******     | Neiel L.  |        | 
 * -----------------------------------------------
 */

import drac_icache_pkg::*;

module icache_checker(
    input  tag_t            tag_i           , 
    input  nway_t           val_bit_i       ,
    input  rdtagport_t      rd_tag_i        ,
    input  rdclineport_t    rd_data_i       ,
    input  cline_t          bypass_data_i   ,
    input  logic[1:0]       fetch_idx_i     ,
    input  logic            req_valid_i     ,
    input  logic            bypass_enable_i ,
    output logic            hit_o           ,  
    output fetch_t          data_o                          
);

wayidx_t  idx          ;
nway_t    cline_hit    ;  
fetch_t   rd_data_sel  ;
fetch_t   bp_data_sel  ;

// tag comparison - mux to avoid Xs propagation
for (genvar i = 0; i < ASSOCIATIVITY; i++) begin:hit_sel 
    assign cline_hit[i] = (val_bit_i[i]) ? (rd_tag_i[i] == tag_i) : '0 ;
end

// find valid cache line
icache_tzc_idx #(
    .P_ASSOCIATIVITY     ( ASSOCIATIVITY     ) ,
    .P_ASSOCIATIVITY_IDX ( ASSOCIATIVITY_IDX )
) tzc_idx (
    .in_i  ( cline_hit ),
    .way_o ( idx       )
);

// hit in a cache line or line delivered
assign hit_o  = |cline_hit;

// subline selection acording to fetch size request
// TODO: parameterize
// In case it gets bigger, a switch-case would be better...
assign rd_data_sel = fetch_idx_i[1]? (fetch_idx_i[0] ? rd_data_i[idx][511:384] : rd_data_i[idx][383:256]) : (fetch_idx_i[0] ? rd_data_i[idx][255:128] : rd_data_i[idx][127:0]) ;
assign bp_data_sel = fetch_idx_i[1]? (fetch_idx_i[0] ? bypass_data_i[511:384]  : bypass_data_i[383:256])  : (fetch_idx_i[0] ? bypass_data_i[255:128]  : bypass_data_i[127:0])  ;

// Mux to avoid Xs propagation
assign data_o = (hit_o & req_valid_i) ? rd_data_sel : bypass_enable_i ? bp_data_sel : '0 ;
                                 
endmodule
