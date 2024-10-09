/* -----------------------------------------------
 * Project Name   : DRAC
 * File           : icache_tzc_idx.sv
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

// A trailing zero counter

import drac_icache_pkg::*;

module icache_tzc_idx
#(
    parameter int unsigned assoc        = drac_icache_pkg::ASSOCIATIVITY     ,
    parameter int unsigned assoc_idx    = drac_icache_pkg::ASSOCIATIVITY_IDX                          
)
(
  input  nway_t   in_i   ,
  output wayidx_t way_o   
);

// zeros counter
always_comb begin
    way_o    = '0;
    for (int unsigned i = 0; i < assoc; i++) begin
        if (in_i[i]) begin
            way_o = i[assoc_idx-1:0];
            break ;
        end
    end
end

endmodule 
