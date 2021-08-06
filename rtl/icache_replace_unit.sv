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
    input  nway_t   way_valid_bits_i ,    
    input  logic    cmp_en_q         ,
    input  ramidx_t cline_index_i    , //-From core 
    output wayidx_t way_to_replace_o ,
    output logic    we_valid_o       ,
    output ramidx_t addr_valid_o     , //Valid address to ram
    output nway_t   data_req_valid_o ,    
    output nway_t   tag_req_valid_o            
);

logic    inval_req           ; 
logic    lfsr_ena            ; 
logic    all_ways_valid      ;

nway_t   way_to_replace_q_oh ; // way to replace (onehot)
wayidx_t a_random_way        ;
wayidx_t a_invalid_way       ;
wayidx_t way_to_replace_q    ;
wayidx_t way_to_replace_d    ;

//--------------------------------------------------------------------------
//----------------------------- Invalidation request
//assign inval_req     = ~flush_ena_i & inval_i; Ahora solo es blockinvalidate

//--------------------------------------------------------------------------
//------------------------------------------------- Invalidation/Replacement
assign addr_valid_o = cline_index_i;

//- To tag ram. In an invalidation only clear valid bits. 
                         // A valid read from core.
assign tag_req_valid_o = (cache_rd_ena_i )          ? '1 :
                                                      way_to_replace_q_oh;

//assign we_valid_o = cache_wr_ena_i | inval_req ; //<---- Estoy resolviendo esto!!!!

//- Chose random replacement if all are valid
//- Linear feedback shift register (LFSR)
assign lfsr_ena   = cache_wr_ena_i & all_ways_valid;

assign way_to_replace_o = (all_ways_valid) ? a_random_way : a_invalid_way;
assign way_to_replace_d = (cmp_en_q) ? way_to_replace_o : way_to_replace_q;

// translate to Onehot
always_comb begin
   way_to_replace_q_oh = '0;
   way_to_replace_q_oh[way_to_replace_q] = 1'b1; 
end

// enable signals for idata memory arrays
assign data_req_valid_o   = (cache_rd_ena_i ) ?                  '1 :
                            (cache_wr_ena_i ) ? way_to_replace_q_oh : '0;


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
