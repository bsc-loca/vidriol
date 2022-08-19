/* -----------------------------------------------
 * Project Name   : DRAC
 * File           : data_sram.sv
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

//Build the ways.
module data_sram (
    input  logic            clk_i  ,
    input  nway_t           req_i  ,
    input  logic            we_i   ,
    input  cline_t          data_i ,
    input  ramidx_t         addr_i ,
    output rdclineport_t    data_o     
);

//The ways are constructed according to the number of ways required.
genvar i;
generate
for ( i=0; i<ICACHE_N_WAY; i++ )begin:way
    sram #(ICACHE_WIDTH,ICACHE_DEPTH) _data_way_ (
        .clk_i       ( clk_i    ),
        .req_i       ( req_i[i] ),
        .we_i        ( we_i     ),
        .data_i      ( data_i   ),
        .addr_i      ( addr_i   ),
        .data_o      ( data_o[i])
    );
end
endgenerate


endmodule

