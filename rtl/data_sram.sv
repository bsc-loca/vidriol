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
    #(
        parameter int unsigned P_ASSOCIATIVITY = drac_icache_pkg::ASSOCIATIVITY    ,
        parameter int unsigned P_WAY_WIDTH     = drac_icache_pkg::WAY_WIDTH        ,
        parameter int unsigned P_WAY_DEPTH     = drac_icache_pkg::WAY_DEPTH
    )
( 
    input  logic         clk_i  ,
    input  nway_t        req_i  , // way id - valid request
    input  logic         we_i   , // write enable
    input  cline_t       data_i ,
    input  idx_t         addr_i ,
    output rdclineport_t data_o  
);

// The srams are built according to the number of ways.
for (genvar k = 0; k < P_ASSOCIATIVITY; k++) begin: way
    sram #(
        .P_SRAM_WIDTH ( P_WAY_WIDTH ) ,
        .P_SRAM_DEPTH ( P_WAY_DEPTH )
    ) _sram_ (
        .clk_i   ( clk_i      ),
        .req_i   ( req_i[k]   ), // valid request
        .we_i    ( we_i       ), // write enable
        .data_i  ( data_i     ),
        .addr_i  ( addr_i     ),
        .data_o  ( data_o[k]  )
    );
end //way

endmodule

