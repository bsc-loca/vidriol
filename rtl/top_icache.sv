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

module top_icache (
    input  logic          clk_i              ,
    input  logic          rstn_i             ,
    input  logic          flush_i            , 
    // core interface                           
    input  ireq_i_t       lagarto_ireq_i     , 
    output iresp_o_t      icache_resp_o      ,
    // mmu interface                         
    input  tresp_i_t      mmu_tresp_i        , 
    output treq_o_t       icache_treq_o      , 
    // ifill interface
    input  ifill_resp_i_t ifill_resp_i       ,
    output ifill_req_o_t  icache_ifill_req_o , 
    // pmu interface
    output logic imiss_time_pmu_o            ,   
    output logic imiss_kill_pmu_o                
);

tag_t         cline_tag_d       ; 
tag_t         cline_tag_q       ; 
ramidx_t      vaddr_index       ;
//nway_t        tag_req_valid     ;      
//nway_t        data_req_valid    ;      
//nway_t        way_req_valid    ;      
nway_t        data_way_req_valid ;      
nway_t        tag_way_req_valid  ;      
nway_t        way_valid_bits    ;      
idx_t         idx_d             ;
idx_t         idx_q             ;
vpn_t         vpn_d             ;
vpn_t         vpn_q             ;
tresp_i_t     mmu_tresp_q       ; 
rdtagport_t   way_tags          ;
rdclineport_t cline_data_rd     ;

logic hit                       ;
logic ifill_req_valid           ;
logic flush_q                   ;
//logic paddr_is_nc               ;
logic replay_valid              ; 
logic valid_ireq_d              ;
logic valid_ireq_q              ;
logic ireq_kill_q               ;
//logic flush_enable              ;
logic cache_rd_ena              ;
logic cache_wr_ena              ;
logic req_valid                 ;
//logic tag_we_valid              ;
logic cmp_enable                ;
logic cmp_enable_q              ;
logic treq_valid                ;
logic valid_bit                 ;
logic icache_resp_valid         ; 
logic ifill_req_was_sent_d      ;
logic ifill_req_was_sent_q      ;
logic ifill_process_started_d   ;
logic ifill_process_started_q   ;
logic tag_we                    ;
logic block_invalidate          ;
logic valid_ifill_resp          ;
logic first_beat                ;
logic final_beat                ;

//TODO: Organizar estas dos nuevas señales, y quitar el ack de la interface.
//assign first_beat = (~|ifill_resp_i.beat) & ifill_resp_i.valid ;
assign final_beat = ( &ifill_resp_i.beat) & ifill_resp_i.valid ;

// It can only accept a request if it is available.
assign valid_ireq_d = (lagarto_ireq_i.valid && !lagarto_ireq_i.kill) || replay_valid  ;

// Address translation request                                
assign icache_treq_o.vpn   = vpn_d                      ;
assign icache_treq_o.valid = treq_valid || valid_ireq_d ;

// It selects virtual address offset according to the type of request, read or write.
assign vaddr_index = ( cache_wr_ena ) ?
        {idx_d[ICACHE_INDEX_WIDTH-1:ICACHE_OFFSET_WIDTH+2],ifill_resp_i.beat} :
         idx_d[ICACHE_INDEX_WIDTH-1:ICACHE_OFFSET_WIDTH];
                     
// Filling request.
assign icache_ifill_req_o.paddr = {cline_tag_d, 
                                   idx_q[ICACHE_INDEX_WIDTH-1:ICACHE_OFFSET_WIDTH+2]};
assign icache_ifill_req_o.valid = ifill_req_valid  && !lagarto_ireq_i.kill ;

// The delivery of the memory block has finished.
assign valid_ifill_resp = ifill_resp_i.valid & final_beat;

// Filling request in fly.
assign ifill_req_was_sent_d = icache_ifill_req_o.valid | 
                              (ifill_req_was_sent_q & ~valid_ifill_resp);

// The delivery of the memory block is started. 
// The memory block is delivered in 4 chunks. We need to know if 
// a block of memory is being written because in case of a kill request arrives 
// during this process, we need to invalidate and ignore the remaining chunks.
assign ifill_process_started_d = ((ifill_resp_i.beat == 2'b00) && ifill_resp_i.valid) ? 1'b1 :
                                  (valid_ifill_resp) ? 1'b0 : ifill_process_started_q;

// A kill request arrives during the filling process. 
// We need to invalidate the delivered block.
assign block_invalidate = (ifill_process_started_q && lagarto_ireq_i.kill) & 
                           ~flush_i;

//TODO: Escribirlo con el ultimo chunk para asegurarse que no ha sido cancelado la
//solicitud. De esa manera nos evitamos el proceso de invalidacion.
// The valid bit is written with the first chunk in order to can invalidate in the next cycles. 
assign valid_bit = 
    (cache_wr_ena && (ifill_resp_i.beat == 2'b00) && !lagarto_ireq_i.kill && !ireq_kill_q) ?
                                                                             1'b1 : 1'b0 ;
//TODO: lo mismo que con el bit de valido                                         
assign tag_we = (cache_wr_ena && (ifill_resp_i.beat == 2'b00)) | block_invalidate ;

// Response 
assign icache_resp_o.vaddr = {vpn_q,idx_q};
assign icache_resp_o.xcpt  = mmu_tresp_q.xcpt && icache_resp_valid;
assign icache_resp_o.valid = icache_resp_valid ;       

//--------------------------------------------------------------
//                      Internal Registers
//--------------------------------------------------------------
assign vpn_d = ( lagarto_ireq_i.valid && !lagarto_ireq_i.kill) ? 
                                            {lagarto_ireq_i.vpn} : vpn_q;
assign idx_d = ( lagarto_ireq_i.valid && !lagarto_ireq_i.kill) ? 
                                            {lagarto_ireq_i.idx} : idx_q;
assign cline_tag_d  = mmu_tresp_q.ppn ; //TODO: I need to add this register 
//--------------------------------------------------------------

icache_ctrl  icache_ctrl (
    .clk_i                   ( clk_i                       ),
    .rstn_i                  ( rstn_i                      ),
    .flush_i                 ( flush_q                     ),
    .cmp_enable_o            ( cmp_enable                  ), //TODO:
    .cache_rd_ena_o          ( cache_rd_ena                ),
    .cache_wr_ena_o          ( cache_wr_ena                ),
    .req_valid_i             ( valid_ireq_q                ),
    .kill_i                  ( ireq_kill_q                 ),
    .kill_d                  ( lagarto_ireq_i.kill         ),
    .ready_o                 ( icache_resp_o.ready         ),
    .resp_valid_o            ( icache_resp_valid           ),
    .tlb_miss_i              ( mmu_tresp_q.miss            ),
    .ptw_valid_i             ( mmu_tresp_q.ptw_v           ),
    .xcpt_valid_i            ( mmu_tresp_q.xcpt            ),
    .treq_valid_o            ( treq_valid                  ),
    .fill_done_i             ( valid_ifill_resp            ),
    .fill_beat_valid_i       ( ifill_resp_i.valid          ),
    .fill_sent_ack_i         ( ifill_req_was_sent_d        ),
    .fill_req_valid_o        ( ifill_req_valid             ),
    .hit_i                   ( hit                         ),
    .miss_o                  ( imiss_time_pmu_o            ),            
    .miss_kill_o             ( imiss_kill_pmu_o            ),            
    .replay_valid_o          ( replay_valid                )          
    //.flush_en_o              ( flush_enable                )   
);                                                               

data_sram _data_sram_(
    .clk_i          ( clk_i                 ),
    .req_i          ( data_way_req_valid    ),
    .we_i           ( cache_wr_ena          ),
    .data_i         ( ifill_resp_i.data     ),
    .addr_i         ( vaddr_index           ),
    .data_o         ( cline_data_rd         ) 
);
     
tag_sram _tag_sram_(
    .clk_i      ( clk_i                             ),  
    .rstn_i     ( rstn_i                            ),  
    .req_i      ( tag_way_req_valid                 ),  
    .we_i       ( tag_we                            ),  
    .vbit_i     ( valid_bit                         ),  
    .flush_i    ( flush_i                           ),  
    .data_i     ( cline_tag_q                       ),  
    .addr_i     ( vaddr_index[RAM_IDX_WIDTH-1:2]    ),  
    .data_o     ( way_tags                          ),  
    .vbit_o     ( way_valid_bits                    )   
);
                                                                        
//top_memory icache_memory(                                             
//    .clk_i            ( /*clk_i              */         ),
//    .rstn_i           ( /*rstn_i             */         ),
//    .tag_req_i        ( /*tag_way_req_valid  */         ), //TODO:
//    .data_req_i       ( /*data_way_req_valid */         ), //TODO:
//    .tag_we_i         ( /*tag_we             */         ),
//    .data_we_i        ( /*cache_wr_ena       */         ),
//    .flush_en_i       ( /*flush_i            */         ),
//    .valid_bit_i      ( /*valid_bit          */         ),
//    .cline_i          ( /*ifill_resp_i.data  */         ),
//    .tag_i            ( /*cline_tag_q        */         ),
//    .addr_i           ( /*vaddr_index        */         ),
//    .tag_way_o        ( /*way_tags           */         ), 
//    .cline_way_o      ( /*cline_data_rd      */         ), 
//    .valid_bit_o      ( /*way_valid_bits     */         )  
//);                    

icache_replace_unit replace_unit(
    .clk_i                   ( clk_i                       ),
    .rstn_i                  ( rstn_i                      ),
    .inval_i                 ( block_invalidate            ),
    .cache_rd_ena_i          ( valid_ireq_d | cache_rd_ena ),
    .cache_wr_ena_i          ( cache_wr_ena                ),
    .way_valid_bits_i        ( way_valid_bits              ),
    //.first_beat_i            ( first_beat                  ),
    //.final_beat_i            ( final_beat                  ),
    //.ifill_resp_end_i        ( valid_ifill_resp            ),
    .valid_beat_i            ( ifill_resp_i.valid          ),
    //.we_valid_o              ( tag_we_valid              ),
    .cmp_en_q                ( cmp_enable_q                ),
    //.way_to_replace_o        ( icache_ifill_req_o.way      ),
    //.data_req_valid_o        ( data_req_valid              ),
    //.tag_req_valid_o         ( tag_req_valid               )            
    //.way_req_valid_o         ( way_req_valid               )            
    .data_way_req_o          ( data_way_req_valid          ),            
    .tag_way_req_o           ( tag_way_req_valid           )              
);                                                               

//TODO:
memrd_t memory_read;
assign memory_read.val_bits = way_valid_bits ;  
assign memory_read.tags     = way_tags       ;  
assign memory_read.data     = cline_data_rd  ;  

icache_checker ichecker(
    .tag_i                   ( cline_tag_d                 ),
    .memory_read_i           ( memory_read                 ),
    .hit_o                   ( hit                         ),
    .data_o                  ( icache_resp_o.data          )
);                                                  
                                                                       
icache_ff icache_ff(                                               
    .clk_i                   ( clk_i                       ),
    .rstn_i                  ( rstn_i                      ),
    .vpn_d                   ( vpn_d                       ),
    .vpn_q                   ( vpn_q                       ),
    .idx_d                   ( idx_d                       ),
    .idx_q                   ( idx_q                       ),
    .flush_d                 ( flush_i                     ),
    .flush_q                 ( flush_q                     ),
    .cline_tag_d             ( cline_tag_d                 ),
    .cline_tag_q             ( cline_tag_q                 ),
    .cmp_enable_d            ( cmp_enable                  ),
    .cmp_enable_q            ( cmp_enable_q                ),
    .valid_ireq_d            ( valid_ireq_d                ),
    .valid_ireq_q            ( valid_ireq_q                ),
    .ireq_kill_d             ( lagarto_ireq_i.kill         ),
    .ireq_kill_q             ( ireq_kill_q                 ),
    .ifill_process_started_d ( ifill_process_started_d     ),
    .ifill_process_started_q ( ifill_process_started_q     ),
    .mmu_tresp_d             ( mmu_tresp_i                 ),
    .mmu_tresp_q             ( mmu_tresp_q                 ),
    .cache_enable_d          ( ifill_req_was_sent_d        ),
    .cache_enable_q          ( ifill_req_was_sent_q        )       
);

endmodule
