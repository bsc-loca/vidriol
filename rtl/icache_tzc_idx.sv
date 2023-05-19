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

module icache_tzc_idx(
  input  nway_t   in_i   ,
  output wayidx_t way_o   
);

// zeros counter
always_comb begin
    way_o    = '0;
    for (int unsigned i = 0; i < ASSOCIATIVITY; i++) begin
        if (in_i[i]) begin
            way_o = i[ASSOCIATIVITY_CLOG2-1:0];
            break ;
        end
    end
end

endmodule 
