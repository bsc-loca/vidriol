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
    input  logic            req_valid_i     ,
    input  logic            bypass_enable_i ,
    output logic            hit_o           ,  
    output cline_t          data_o              
);

wayidx_t  idx       ;
nway_t    cline_hit ;  
nway_t    cline_hit_tmp ;  

// tag comparison - mux to avoid Xs propagation
genvar i;
generate
for (i=0;i<ASSOCIATIVITY;i++) begin:hit_sel 
    assign cline_hit[i] = (val_bit_i[i]) ? (rd_tag_i[i] == tag_i) : '0 ;
end
endgenerate

// find valid cache line
icache_tzc_idx tzc_idx (
    .in_i  ( cline_hit  ),
    .way_o ( idx        )
);

// hit in a cache line or line delivered
assign hit_o  = |{cline_hit,bypass_enable_i} ;

// Mux to avoid Xs propagation
assign data_o = (hit_o & req_valid_i) ? rd_data_i[idx] : '0 ;
                                 
endmodule
