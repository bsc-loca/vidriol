/* -----------------------------------------------
 * Project Name   : DRAC
 * File           : top_icache.sv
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

// Logical unit of the cache replacement.
// Valid bit invalidation and replacement strategy

module icache_pb_replace_unit 
import instance_icache_pkg::*;
#(
    parameter int unsigned  P_ASSOCIATIVITY     = instance_icache_pkg::ASSOCIATIVITY    ,
    parameter int unsigned  P_ASSOCIATIVITY_IDX = $clog2(P_ASSOCIATIVITY)           ,
    parameter type          p_nway_t            = logic[P_ASSOCIATIVITY-1:0]        ,
    parameter type          p_wayidx_t          = logic[P_ASSOCIATIVITY_IDX-1:0]
)(
    input  logic        clk_i               ,
    input  logic        rstn_i              ,
    input  logic        lfsr_valid_i        ,
    input  logic        cache_wr_ena_i      ,
    input  p_nway_t     way_valid_bits_i    ,
    output p_nway_t     data_way_req_o    
);

logic    lfsr_ena            ; 
logic    all_ways_valid      ;

p_nway_t   way_to_replace_oh ; // way to replace (onehot)
p_wayidx_t a_random_way        ;
p_wayidx_t an_invalid_way      ;
p_wayidx_t way_to_replace      ;

assign data_way_req_o = cache_wr_ena_i ? way_to_replace_oh : '0 ;

// Choose random replacement if all ways are valid
assign lfsr_ena = lfsr_valid_i & all_ways_valid;

// If all ways are valid we select a random way, otherwise, we select an invalid way.
assign way_to_replace = (all_ways_valid) ? a_random_way : an_invalid_way;

// translate to Onehot
always_comb begin
   way_to_replace_oh = '0;
   way_to_replace_oh[way_to_replace] = 1'b1; 
end

// generate a random way index
icache_lfsr #(
    .P_ASSOCIATIVITY    ( P_ASSOCIATIVITY       ),
    .P_ASSOCIATIVITY_IDX( P_ASSOCIATIVITY_IDX   ),
    .p_wayidx_t         ( p_wayidx_t            )
) lfsr (
    .clk_i          ( clk_i         ),
    .rstn_i         ( rstn_i        ),
    .enable_i       ( lfsr_ena & cache_wr_ena_i), // Can we use the cache_wr_ena_i as somehat of a "chip_selector"? 
    .way_sel_o      ( a_random_way  )
);

// find invalid cache line
icache_tzc #(
    .P_ARRAY_SIZE   ( P_ASSOCIATIVITY   ),
    .p_array_t      ( p_nway_t          ),
    .p_idx_t        ( p_wayidx_t        )
) tzc (
    .in_i           ( ~way_valid_bits_i  ),
    .sel_o          (  an_invalid_way     ),
    .empty_o        (  all_ways_valid    )
);

endmodule
