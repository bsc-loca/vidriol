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

module data_sram 
import drac_icache_pkg::*;
(
    input  logic            clk_i  ,
    input  nway_t           req_i  ,
    input  logic            we_i   ,
    input  cline_t          data_i ,
    input  ramidx_t         addr_i ,
    output rdclineport_t    data_o     
);

// The srams are built according to the number of sublines.
// each sram holds all ways
for (genvar i=0; i<NSUBLINE; i++ ) begin:subline
    sram #(
        WAY_WIDTH/NSUBLINE      , // SRAM_WIDTH
        WAY_DEPTH*ASSOCIATIVITY   // SRAM_DEPTH
    ) _subline_ (
        .clk_i       ( clk_i    ),
        .req_i       ( req_i[i] ),
        .we_i        ( we_i     ),
        .data_i      ( data_i   ),
        .addr_i      ( addr_i   ),
        .data_o      ( data_o[i])
    );
end

endmodule

