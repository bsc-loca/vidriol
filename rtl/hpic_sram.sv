/* -----------------------------------------------
 * Project Name   : DRAC
 * File           : sram.sv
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

module hpic_sram
import instance_icache_pkg::*;
#(
    parameter P_SRAM_WIDTH = 32 , 
    parameter P_SRAM_DEPTH = 64  
)(
    input  logic                             clk_i       ,
    input  logic                             req_i       ,
    input  logic                             we_i        ,
    input  logic  [P_SRAM_WIDTH-1:0]         data_i      ,
    input  logic  [$clog2(P_SRAM_DEPTH)-1:0] addr_i      ,
    output logic  [P_SRAM_WIDTH-1:0]         data_o
);

logic [P_SRAM_WIDTH-1:0] memory [P_SRAM_DEPTH-1:0];

always_ff @(posedge clk_i) begin
    if(req_i) begin
        if(we_i)
            memory[addr_i] <= data_i;
        data_o <= memory[addr_i];
    end
end

endmodule

