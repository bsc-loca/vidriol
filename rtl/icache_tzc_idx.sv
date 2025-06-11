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
#(
    parameter int unsigned  P_ASSOCIATIVITY     = instance_icache_pkg::ASSOCIATIVITY,
    parameter int unsigned  P_ASSOCIATIVITY_IDX = $clog2(P_ASSOCIATIVITY)           ,
    parameter type          p_nway_t            = logic[P_ASSOCIATIVITY-1:0]        ,
    parameter type          p_wayidx_t          = logic[P_ASSOCIATIVITY_IDX-1:0]                
)
(
  input  p_nway_t   in_i   ,
  output p_wayidx_t way_o   
);

// $assert (P_ASSOCIATIVITY == 4)
// else   $error(1, "iCache configuration error: icache_tzc_idx (decoder) associativity is 4. Recommendation to change the RTL in order to fit it!");

// zeros counter
always_comb begin
    way_o    = '0;
    if (in_i[0]) way_o = 2'b00;
    else if (in_i[1]) way_o = 2'b01;
    else if (in_i[2]) way_o = 2'b10;
    else if (in_i[3]) way_o = 2'b11;
    else way_o = '0;

    // Think in implement a parametric and synthesizable decoder
    /*
    for (int unsigned i = 0; i < P_ASSOCIATIVITY; i++) begin
        if (in_i[i]) begin
            way_o = i[P_ASSOCIATIVITY_IDX-1:0];
            break ;
        end
    end*/
end

endmodule 
