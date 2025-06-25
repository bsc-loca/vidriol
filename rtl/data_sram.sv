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
import instance_icache_pkg::*;
    #(
        parameter int unsigned  P_ASSOCIATIVITY = instance_icache_pkg::ASSOCIATIVITY            ,
        parameter int unsigned  P_WAY_WIDTH     = instance_icache_pkg::WAY_WIDTH                ,
        parameter int unsigned  P_WAY_DEPTH     = instance_icache_pkg::WAY_DEPTH                ,
        parameter int unsigned  P_INDEX_WIDTH   = $clog2(P_WAY_DEPTH)                       ,
        parameter type          p_nway_t        = logic[P_ASSOCIATIVITY-1:0]                ,
        parameter type          p_cline_t       = logic[P_WAY_WIDTH-1:0]                    , 
        parameter type          p_idx_t         = logic[P_INDEX_WIDTH-1:0]                  ,
        parameter type          p_data_o        = logic[P_ASSOCIATIVITY-1:0][P_WAY_WIDTH-1:0]
)
( 
    input   logic        clk_i  ,
    input   p_nway_t     req_i  , // way id - valid request
    input   logic        we_i   , // write enable
    input   p_cline_t    data_i ,
    input   p_idx_t      addr_i ,
    output  p_data_o     data_o  
);

// The srams are built according to the number of ways.
for (genvar k = 0; k < P_ASSOCIATIVITY; k++) begin: way
    hpic_sram #(
        .P_SRAM_WIDTH ( P_WAY_WIDTH ) ,
        .P_SRAM_DEPTH ( P_WAY_DEPTH )
    ) sram_ (
        .clk_i   ( clk_i      ),
        .req_i   ( req_i[k]   ), // valid request
        .we_i    ( we_i       ), // write enable
        .data_i  ( data_i     ),
        .addr_i  ( addr_i     ),
        .data_o  ( data_o[k]  )
    );
end //way

endmodule

