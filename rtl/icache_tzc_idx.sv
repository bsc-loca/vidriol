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

module icache_tzc_idx
    //import drac_icache_pkg::*;
#(
    parameter int unsigned  P_ASSOCIATIVITY     = drac_icache_pkg::ASSOCIATIVITY        ,
    parameter int unsigned  P_ASSOCIATIVITY_IDX = drac_icache_pkg::ASSOCIATIVITY_IDX    ,
    parameter type          p_nway_t            = logic[P_ASSOCIATIVITY-1:0]            ,
    parameter type          p_wayidx_t          = logic[P_ASSOCIATIVITY_IDX-1:0]                
)
(
  input  p_nway_t   in_i   ,
  output p_wayidx_t way_o   
);

// zeros counter
always_comb begin
    way_o    = '0;
    for (int unsigned i = 0; i < P_ASSOCIATIVITY; i++) begin
        if (in_i[i]) begin
            way_o = i[P_ASSOCIATIVITY_IDX-1:0];
            break ;
        end
    end
end

endmodule 
