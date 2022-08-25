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
    input  logic    clk_i              ,  
    input  logic    rstn_i             ,  
    input  logic    flush_i            ,  
    // core interface                              
    input  dreq_t   dreq_i             ,  
    output drsp_t   dresp_o            ,  
    // mmu interface                       
    input  trsp_t   tresp_i            , 
    output treq_t   treq_o             , 
    // L2 interface                            
    input  frsp_t   fresp_i            ,
    output freq_t   freq_o             , 
    // pmu interface                       
    output logic    imiss_time_pmu_o   ,   
    output logic    imiss_kill_pmu_o                         
);

tag_t         tag_d              ; 
tag_t         tag_q              ; 
ramidx_t      vaddr_index        ; 
//nway_t        data_way_req_valid ;      
//nway_t        tag_way_req_valid  ;      
nway_t        way_valid_bits     ;      
idx_t         idx_d              ;
idx_t         idx_q              ;
vpn_t         vpn_d              ;
vpn_t         vpn_q              ;
trsp_t        tresp_q            ; 
rdtagport_t   way_tags_rd        ;
rdclineport_t cline_data_rd      ;
freq_t        s3_freq            ; 
frsp_t        frsp_q             ;

logic s2_hit_or_xcpt   ;
logic s2_flush_or_kill ;
logic s2_valid_req     ;
logic s2_kill                   ;
logic s2_flush                  ;
logic hit                       ;
//logic ifill_req_valid           ;
logic replay_valid              ; 
logic valid_ireq_d              ;
logic valid_ireq_q              ;
//logic cache_rd_ena              ;
logic cache_wr_ena              ;
logic req_valid                 ;
logic cmp_enable                ;
logic cmp_enable_q              ;
//logic treq_valid                ;
logic valid_bit                 ;
///logic icache_resp_valid         ; 
logic fill_req_infly_d          ;
logic fill_req_infly_q          ;
logic ifill_process_started_d   ;
logic ifill_process_started_q   ;
logic tag_we                    ;
//logic block_invalidate          ;
logic fill_rsp_done             ;
logic first_beat                ;
logic final_beat                ;
logic s3_ready                  ;
logic bypass_enable             ;

//--------------------------------------------------------------
//                      Stage 1
//--------------------------------------------------------------
nway_t data_req_valid, wr_req_valid, tag_req_valid  ;

// It can only accept a request if it is available.
assign valid_ireq_d = dreq_i.valid | replay_valid  ;

// Address translation request                                
assign treq_o.vpn   = vpn_d        ;
assign treq_o.valid = valid_ireq_d ;

// It selects virtual address offset according to the type of request, read or write.
assign vaddr_index = ( cache_wr_ena ) ?
        {idx_d[ICACHE_INDEX_WIDTH-1:ICACHE_OFFSET+2],frsp_q.beat} :
         idx_d[ICACHE_INDEX_WIDTH-1:ICACHE_OFFSET];



// The delivery of the memory block has finished.
assign final_beat       = ( &frsp_q.beat) & frsp_q.valid ;
assign fill_rsp_done    = frsp_q.valid & final_beat;
//TODO: Escribirlo con el ultimo chunk para asegurarse que no ha sido cancelado la
//solicitud. De esa manera nos evitamos el proceso de invalidacion.
// The valid bit is written with the first chunk in order to can invalidate in the next cycles. 
//assign valid_bit = 
//    (cache_wr_ena && (fresp_i.beat == 2'b00) && !dreq_i.kill && !ireq_kill_q) ?
//                                                                             1'b1 : 1'b0 ;
assign valid_bit = cache_wr_ena & fill_rsp_done &~ s3_ctrl.flush_kill ;  

// data and tag read/writes - valid request for each way 
assign data_req_valid = (valid_ireq_d) ? '1 : wr_req_valid ;
assign tag_req_valid  = (valid_ireq_d) ? '1 : (valid_bit) ? wr_req_valid : '0 ;

//TODO: lo mismo que con el bit de valido                                         
//assign tag_we = (cache_wr_ena && (frsp_q.beat == 2'b00)) | block_invalidate ;


icache_replace_unit replace_unit(
    .clk_i                   ( clk_i                       ),
    .rstn_i                  ( rstn_i                      ),
    .inval_i                 ( /*block_invalidate */       ),
    .cache_rd_ena_i          ( valid_ireq_d /*| cache_rd_ena*/ ),
    .cache_wr_ena_i          ( cache_wr_ena                ),
    .way_valid_bits_i        ( way_valid_bits              ),
    .valid_beat_i            ( frsp_q.valid                ),
    .cmp_en_q                ( s2_valid_req                ),
    .data_way_req_o          ( wr_req_valid                )
    //,            
    //.tag_way_req_o           ( tag_way_req_valid           )              
);                                                               


data_sram _data_sram_(
    .clk_i          ( clk_i                 ),
    .req_i          ( data_req_valid        ),
    .we_i           ( cache_wr_ena          ),
    .data_i         ( frsp_q.data          ),
    .addr_i         ( vaddr_index           ),
    .data_o         ( cline_data_rd         ) 
);
     
tag_sram _tag_sram_(
    .clk_i      ( clk_i                             ),  
    .rstn_i     ( rstn_i                            ),  
    .req_i      ( tag_req_valid                     ),  
    .we_i       ( valid_bit                         ),  
    .vbit_i     ( valid_bit                         ),  
    .flush_i    ( flush_i                           ),  
    .data_i     ( tag_q                             ),  
    .addr_i     ( vaddr_index[RAM_IDX_WIDTH-1:2]    ),  
    .data_o     ( way_tags_rd                       ),  
    .vbit_o     ( way_valid_bits                    )   
);

//--------------------------------------------------------------
//                      Stage 2
//--------------------------------------------------------------
logic beatid_sel ;
cline_t data_rd_mem ;

// because the tlb could response with a xcpt
assign s2_hit_or_xcpt   = hit | tresp_q.xcpt; 
assign s2_flush_or_kill = s2_flush | s2_kill; 
assign s2_valid_req     = valid_ireq_q &~ s2_flush_or_kill ;

//data bypass
assign beatid_sel    = (idx_d[ICACHE_OFFSET+1:ICACHE_OFFSET] == frsp_q.beat) ;
assign bypass_enable = cache_wr_ena & frsp_q.valid & beatid_sel;



// Response to core 
assign dresp_o.data  = bypass_enable ? frsp_q.data : data_rd_mem    ;
assign dresp_o.vaddr = {vpn_q,idx_q}                                ;
assign dresp_o.xcpt  = tresp_q.xcpt & s2_valid_req                  ;
assign dresp_o.valid = (hit & s2_valid_req) | bypass_enable         ;       
assign dresp_o.ready = (s2_hit_or_xcpt |~ valid_ireq_q) &~ s2_flush 
                       & (s3_ready &~ s3_ctrl.valid)                ;

icache_checker ichecker(
    .tag_i       ( tag_d          ),    
    .val_bit_i   ( way_valid_bits ),    
    .rd_tag_i    ( way_tags_rd    ),    
    .rd_data_i   ( cline_data_rd  ),    
    .req_valid_i ( valid_ireq_q   ),
    .hit_o       ( hit            ),    
    .data_o      ( data_rd_mem    )     
);                                              

assign ctrl_to_s3.valid = valid_ireq_q & (tresp_q.miss |~ s2_hit_or_xcpt) 
                          &~ s2_flush_or_kill ;

assign ctrl_to_s3.tlbmiss    = tresp_q.miss      ;
assign ctrl_to_s3.xcpt       = tresp_q.xcpt      ;
assign ctrl_to_s3.dmiss      = ~s2_hit_or_xcpt   ;
assign ctrl_to_s3.flush_kill = s2_flush_or_kill  ;

//--------------------------------------------------------------
//                      Stage 3
//--------------------------------------------------------------
ctrls3_t ctrl_to_s3, s3_ctrl;

// Filling request.
assign s3_freq.paddr = {tag_d,idx_q[ICACHE_INDEX_WIDTH-1:ICACHE_OFFSET+2]};
assign s3_freq.valid = s3_ctrl.valid & s3_ctrl.dmiss &~ s3_ctrl.tlbmiss;


icache_ctrl  icache_ctrl (
    .clk_i                   ( clk_i                       ),
    .rstn_i                  ( rstn_i                      ),
    .ctrl_i                  ( s3_ctrl                     ),
    .flush_i                 ( flush_q                     ),
    //.cmp_enable_o            ( cmp_enable                  ), //TODO:
    .cache_rd_ena_o          ( /*cache_rd_ena*/                ),
    .cache_wr_ena_o          ( cache_wr_ena                ),
    .req_valid_i             ( /*valid_ireq_q */           ),
    .kill_i                  ( ireq_kill_q                 ),
    .kill_d                  ( dreq_i.kill                 ),
    .ready_o                 ( s3_ready                    ),
    //.resp_valid_o            ( icache_resp_valid           ),
    .tlb_miss_i              ( /*tresp_q.miss*/                ),
    .ptw_valid_i             ( tresp_q.ptw_v               ),
    .xcpt_valid_i            ( /*tresp_q.xcpt*/                ),
    .treq_valid_o            ( /*treq_valid*/                  ),
    .fill_done_i             ( fill_rsp_done               ),
    .fill_beat_valid_i       ( frsp_q.valid                ),
    .fill_sent_ack_i         ( fill_req_infly_d            ),
    //.fill_req_valid_o        ( ifill_req_valid             ),
    .hit_i                   ( hit                         ),
    .miss_o                  ( imiss_time_pmu_o            ),            
    .miss_kill_o             ( imiss_kill_pmu_o            ),
    .replay_valid_o          ( replay_valid                )          
);                                                               



// Filling request in fly.
//assign ifill_req_was_sent_d = freq_o.valid | (ifill_req_was_sent_q & ~fill_rsp_done);
assign fill_req_infly_d = freq_o.valid | (fill_req_infly_q & ~fill_rsp_done);

// The delivery of the memory block is started. 
// The memory block is delivered in 4 chunks. We need to know if 
// a block of memory is being written because in case of a kill request arrives 
// during this process, we need to invalidate and ignore the remaining chunks.
assign ifill_process_started_d = ((fresp_i.beat == 2'b00) && fresp_i.valid) ? 1'b1 :
                                  (fill_rsp_done) ? 1'b0 : ifill_process_started_q;

// A kill request arrives during the filling process. 
// We need to invalidate the delivered block.
//assign block_invalidate = (ifill_process_started_q && dreq_i.kill) & 
//                           ~flush_i;




//--------------------------------------------------------------
//                      Internal Registers
//--------------------------------------------------------------
assign vpn_d = (dreq_i.valid && !dreq_i.kill) ? dreq_i.vpn : vpn_q;
assign idx_d = (dreq_i.valid && !dreq_i.kill) ? dreq_i.idx : idx_q;
assign tag_d = (valid_ireq_q &~ tresp_q.miss) ? tresp_q.ppn : tag_q ;  
//--------------------------------------------------------------


                                                                        





//ff to stage 2

//always_ff @(posedge clk_i or negedge rstn_i) begin
//    if(!rstn_i) begin 
//        s2_kill <= '0    ;
//    end
//    else begin        
//        s2_kill <= data_d;
//    end
//end


icache_ff icache_ff(                                               
    .clk_i                   ( clk_i                       ),
    .rstn_i                  ( rstn_i                      ),
    .vpn_d                   ( vpn_d                       ),
    .vpn_q                   ( vpn_q                       ),
    .idx_d                   ( idx_d                       ),
    .idx_q                   ( idx_q                       ),
    .flush_d                 ( flush_i                     ),
    .flush_q                 ( s2_flush                    ),
    .cline_tag_d             ( tag_d                       ),
    .cline_tag_q             ( tag_q                       ),
    .cmp_enable_d            ( cmp_enable                  ),
    .cmp_enable_q            ( cmp_enable_q                ),
    .valid_ireq_d            ( valid_ireq_d                ),
    .valid_ireq_q            ( valid_ireq_q                ),
    .ireq_kill_d             ( dreq_i.kill                 ),
    .ireq_kill_q             ( s2_kill                     ),
    .ifill_process_started_d ( ifill_process_started_d     ),
    .ifill_process_started_q ( ifill_process_started_q     ),
    .mmu_tresp_d             ( tresp_i                     ),
    .mmu_tresp_q             ( tresp_q                     ),
    .cache_enable_d          ( fill_req_infly_d            ),
    .cache_enable_q          ( fill_req_infly_q            )       
);

//ff to stage 3
always_ff @(posedge clk_i or negedge rstn_i) begin
    if(!rstn_i) begin 
        s3_ctrl <= '0 ;
    end
    else begin        
        s3_ctrl <= ctrl_to_s3;
    end
end


// input and outputs  from/to L2 
always_ff @(posedge clk_i or negedge rstn_i) begin
    if(!rstn_i) begin 
        freq_o  <= '0 ;
        frsp_q  <= '0 ;
    end
    else begin        
        freq_o   <= s3_freq ;
        frsp_q   <= fresp_i ;
    end
end





endmodule
