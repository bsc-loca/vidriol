/* -----------------------------------------------
 * Project Name   : DRAC
 * File           : reg_ff_d.sv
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

module reg_ff_d 
import instance_icache_pkg::*;
#(
    parameter type vector_t = logic 
)(
    input  logic     clk   , // clock 
    input  logic     rstn  , // system reset
    input  vector_t  d     , // input value
    output vector_t  q       // register value
);

always_ff @(posedge clk or negedge rstn) begin
    if(!rstn) q <= '0 ; 
    else      q <= d  ;
end

endmodule
