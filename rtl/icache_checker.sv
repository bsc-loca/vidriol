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
    input  tag_t     tag_i         , 
    input  memrd_t   memory_read_i ,        
    output logic     hit_o         ,  
    output cline_t   data_o             

);

wayidx_t  idx       ;
nway_t    cline_hit ;  

// tag comparison
genvar i;
generate
for (i=0;i<ICACHE_N_WAY;i++) begin : tag_cmp
    assign cline_hit[i] = (memory_read_i.tags[i] == tag_i) & memory_read_i.val_bits[i];
end
endgenerate

// find valid cache line
icache_tzc_idx tzc_idx (
    .in_i  ( cline_hit  ),
    .way_o ( idx        )
);

//TODO:
//`ifdef FETCH_ONE_INST
//`else
//`endif
assign data_o = memory_read_i.data[idx] ;
assign hit_o  = |cline_hit;
                                 
endmodule
