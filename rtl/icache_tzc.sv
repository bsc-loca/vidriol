/* -----------------------------------------------
 * Project Name   : DRAC
 * File           : icache_tzc.sv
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

module icache_tzc 
import instance_icache_pkg::*;
#(
    parameter int unsigned  P_ARRAY_SIZE        = 0     ,
    parameter int unsigned  P_ARRAY_SIZE_IDX    = $clog2(P_ARRAY_SIZE),
    parameter type          p_array_t           = logic[P_ARRAY_SIZE-1:0] ,
    parameter type          p_idx_t             = logic[P_ARRAY_SIZE_IDX-1:0]                           
)(
  input  p_array_t in_i     , // array to evaluate
  output p_idx_t   sel_o    , // element from the array selected
  output logic   empty_o    // Asserted if all bits in in_i are zero
); 

// zeros counter
always_comb begin
    sel_o    = '0;
    /*if (in_i[0]) sel_o = 2'b00;
    else if (in_i[1]) sel_o = 2'b01;
    else if (in_i[2]) sel_o = 2'b10;
    else if (in_i[3]) sel_o = 2'b11;
    else sel_o = '0;*/
    
    for (int unsigned i = 0; i < P_ARRAY_SIZE; i++) begin
        if (in_i[i]) begin
            sel_o = p_idx_t'(i);
            break ;
        end
    end
end

assign empty_o = ~|in_i ;

endmodule 
