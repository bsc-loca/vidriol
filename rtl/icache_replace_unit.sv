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

import drac_icache_pkg::*;

module icache_replace_unit (
    input           clk_i            ,
    input           rstn_i           ,
    input  logic    lfsr_valid_i     ,
    input  logic    cache_rd_ena_i   ,
    input  logic    cache_wr_ena_i   ,
    input  logic    valid_beat_i     ,
    input  nway_t   way_valid_bits_i ,    
    input  logic    cmp_en_q         ,
    output nway_t   data_way_req_o    
    //,            
    //output nway_t   tag_way_req_o                  
);

logic    inval_req           ; 
logic    lfsr_ena            ; 
logic    all_ways_valid      ;

nway_t   way_to_replace_q_oh ; // way to replace (onehot)
wayidx_t a_random_way        ;
wayidx_t a_invalid_way       ;
wayidx_t way_to_replace_q    ;
wayidx_t way_to_replace_d    ;
wayidx_t way_to_replace      ;

// TODO!! .. al parecer es necesario tener una para datos y otra para tags. Si se setea
// a 0's la de tags cuando no esta siendo accesada, crea fallo en el boot.
// Es interesante analizar a futuro.
//assign data_way_req_o = (cache_wr_ena_i & valid_beat_i) ? way_to_replace_q_oh : '0 ;
assign data_way_req_o = cache_wr_ena_i ? way_to_replace_q_oh : '0 ;

//assign tag_way_req_o  = (cache_rd_ena_i ) ?                  '1 :
//                        way_to_replace_q_oh;

// Choose random replacement if all ways are valid
assign lfsr_ena = lfsr_valid_i & all_ways_valid;

// If all ways are valid we select a random way, otherwise, we select an invalid way.
assign way_to_replace = (all_ways_valid) ? a_random_way : a_invalid_way;

// Save the way selected, acording the last read.
assign way_to_replace_d = (cmp_en_q) ? way_to_replace : way_to_replace_q;

// translate to Onehot
always_comb begin
   way_to_replace_q_oh = '0;
   way_to_replace_q_oh[way_to_replace_q] = 1'b1; 
end

// generate a random way index
icache_lfsr lfsr (
    .clk_i          ( clk_i         ),
    .rstn_i         ( rstn_i        ),
    .enable_i       ( lfsr_ena      ),
    .way_sel_o      ( a_random_way  )
);

// find invalid cache line
icache_tzc #(
    .ARRAY_SIZE ( ASSOCIATIVITY ),
    .array_t    ( nway_t       ),
    .idx_t      ( wayidx_t     )
) tzc (
    .in_i           ( ~way_valid_bits_i  ),
    .sel_o          (  a_invalid_way     ),
    .empty_o        (  all_ways_valid    )
);

// register 
always_ff @(posedge clk_i or negedge rstn_i) begin 
    if (!rstn_i) way_to_replace_q <= '0;
    else         way_to_replace_q <= way_to_replace_d;
end

endmodule
