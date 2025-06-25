/* -----------------------------------------------
 * Project Name   : DRAC
 * File           : reg_ff_sr.sv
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

module reg_ff_sr
import instance_icache_pkg::*; 
#(
    parameter type vector_t = logic 
)(
    input  logic     clk   , // clock 
    input  logic     rstn  , // system reset
    input  logic     s     , // set value
    input  logic     r     , // reset value
    input  vector_t  d     , // input value
    output vector_t  q       // register value
);

logic reset;
assign reset = !rstn | r;

always_ff @(posedge clk or negedge rstn) begin
    if(!rstn)   q <= '0        ;
    else if (r) q <= '0        ;
    else        q <= s ? d : q ;
end

endmodule
