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

import drac_icache_pkg::*;


//- Logical unit of cache replacement.
//- Valid bit invalidation and replacement strategy

module icache_replace_unit (
    input           clk_i            ,
    input           rstn_i           ,
    input  logic    inval_i          ,
    input  logic    flush_ena_i      ,
    input  logic    cache_rd_ena_i   ,
    input  logic    cache_wr_ena_i   ,
    input  logic    ifill_resp_end_i ,
    input  logic    first_beat_i     ,
    input  logic    final_beat_i     ,
    input  logic    valid_beat_i     ,
    input  nway_t   way_valid_bits_i ,    
    input  logic    cmp_en_q         ,
    output wayidx_t way_to_replace_o ,
    //output logic    we_valid_o       ,
    //output nway_t   data_req_valid_o ,    
    //output nway_t   tag_req_valid_o            
    output nway_t   data_way_req_o   ,            
    output nway_t   tag_way_req_o                  
);

logic    inval_req           ; 
logic    lfsr_ena            ; 
logic    all_ways_valid      ;

nway_t   way_to_replace_q_oh ; // way to replace (onehot)
wayidx_t a_random_way        ;
wayidx_t a_invalid_way       ;
wayidx_t way_to_replace_q    ;
wayidx_t way_to_replace_d    ;



// way selection, for reads all ways are read, in writes we need to select a way.
//assign tag_req_valid_o    = (cache_rd_ena_i ) ? '1 : way_to_replace_q_oh;
//assign data_req_valid_o   = (cache_rd_ena_i ) ?                  '1 :
//                            (cache_wr_ena_i ) ? way_to_replace_q_oh : '0;
// Ojo!! .. al parecer es necesario tener una para datos y otra para tags. Ya que cuando
// se continua escribiendo en la memoria de datos, los tags se estan escribiendo. Y al
// parecer esto provoca fallos en el boot.

assign data_way_req_o = (cache_rd_ena_i ) ?                  '1 :
                        (cache_wr_ena_i & valid_beat_i) ? way_to_replace_q_oh : '0 ;

assign tag_way_req_o  = (cache_rd_ena_i ) ?                  '1 :
                        //((cache_wr_ena_i & first_beat_i) | inval_i ) ? 
                        way_to_replace_q_oh;

// Choose random replacement if all ways are valid
assign lfsr_ena = cache_wr_ena_i & all_ways_valid;

// If all ways are valid we select a random way, otherwise, we select an invalid way.
assign way_to_replace_o = (all_ways_valid) ? a_random_way : a_invalid_way;

//TODO:<<<<<-------- Estoy resolviendo esto ---->>>
assign way_to_replace_d = (cmp_en_q) ? way_to_replace_o : way_to_replace_q;

// translate to Onehot
always_comb begin
   way_to_replace_q_oh = '0;
   way_to_replace_q_oh[way_to_replace_q] = 1'b1; 
end

// generate random cacheline index
icache_lfsr lfsr (
    .clk_i          ( clk_i         ),
    .rstn_i         ( rstn_i        ),
    .enable_i       ( lfsr_ena      ),
    .way_sel_o      ( a_random_way  )
);


// find invalid cache line
icache_tzc tzc (
    .in_i           ( ~way_valid_bits_i  ),
    .inval_way_o    (  a_invalid_way     ),
    .empty_o        (  all_ways_valid    )
);


// register 
always_ff @(posedge clk_i or negedge rstn_i) begin 
    if (!rstn_i) way_to_replace_q <= '0;
    else         way_to_replace_q <= way_to_replace_d;
end



endmodule
