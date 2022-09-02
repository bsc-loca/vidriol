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
dreq_t        s2_dreq            ;  

ctrls3_t ctrl_to_s3, s3_ctrl;

logic s1_reqv_nobyps   ;
logic s2_reqv_nobyps   ;
logic s2_hit_or_xcpt   ;
logic s2_flush_or_kill ;
logic s2_kill                   ;
logic s2_flush                  ;
logic hit                       ;
logic replay_valid              ;
logic replay_from_s3            ;
logic cache_wr_ena              ;
logic req_valid                 ;
logic cmp_enable                ;
logic cmp_enable_q              ;
logic valid_bit                 ;
logic fill_req_infly_d          ;
logic fill_req_infly_q          ;
logic ifill_process_started_d   ;
logic ifill_process_started_q   ;
logic tag_we                    ;
logic fill_rsp_done             ;
logic first_beat                ;
logic final_beat                ;
logic s3_ready                  ;
logic beat_bypass_enable             ;
logic block_sram                ;

//--------------------------------------------------------------
//                      Stage 1
//--------------------------------------------------------------
nway_t data_req_valid, wr_req_valid, tag_req_valid  ;
logic s1_new_request ;

assign s1_new_request = dreq_i.valid | replay_from_s3  ;
assign s1_reqv_nobyps = s1_new_request &~ block_sram   ;

// Address translation request                                
assign treq_o.vpn   = vpn_d          ;
assign treq_o.valid = s1_new_request ;

// It selects virtual address offset according to the type of request, read or write.
assign vaddr_index = ( cache_wr_ena ) ?
        {idx_d[ICACHE_INDEX_WIDTH-1:ICACHE_OFFSET+2],frsp_q.beat} :
         idx_d[ICACHE_INDEX_WIDTH-1:ICACHE_OFFSET];

// The delivery of the memory block has finished.
assign final_beat       = ( &frsp_q.beat) & frsp_q.valid ;
assign fill_rsp_done    = frsp_q.valid & final_beat;

// data and tag read/writes - valid request for each way 
assign data_req_valid = (s1_reqv_nobyps) ? '1 : wr_req_valid ;
assign tag_req_valid  = (s1_reqv_nobyps) ? '1 : (valid_bit) ? wr_req_valid : '0 ;
assign valid_bit = cache_wr_ena & fill_rsp_done &~ s3_ctrl.flush_kill ;  

icache_replace_unit replace_unit(
    .clk_i                   ( clk_i                       ),
    .rstn_i                  ( rstn_i                      ),
    .inval_i                 ( /*block_invalidate */       ),
    .cache_rd_ena_i          ( s1_reqv_nobyps              ),
    .cache_wr_ena_i          ( cache_wr_ena                ),
    .way_valid_bits_i        ( way_valid_bits              ),
    .valid_beat_i            ( frsp_q.valid                ),
    .cmp_en_q                ( s2_reqv_nobyps              ),
    .data_way_req_o          ( wr_req_valid                )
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
logic beatid_sel        ;
logic next_idx_hit      ;
logic next_beatid_sel   ;
logic next_beatid_valid ;
logic req_need_byps     ;
logic s2_byps_idx_hit   ;
logic bypass_request    ;

logic s2_byps_idx_is_equal;
logic s2_byps_tag_is_equal;
logic next_idx_is_equal   ;
logic unprocessable_request;

logic [1:0] next_beatid ;

cline_t data_rd_mem, cline_bypassed_d, cline_bypassed_q;
cline_t pending_tobypsed_q, pending_tobypsed_d ;

// because the tlb could response with a xcpt
assign s2_hit_or_xcpt   = hit | tresp_q.xcpt; 
assign s2_flush_or_kill = s2_flush | s2_kill; 

//------------------
//data bypass
assign bypass_request = s2_dreq.valid &~ s2_reqv_nobyps ;
// the chunck request has been delivered.
assign beatid_sel         = idx_d[ICACHE_OFFSET+1:ICACHE_OFFSET] == frsp_q.beat & block_sram ;
assign beat_bypass_enable = block_sram & frsp_q.valid & beatid_sel;
// new request from core while the srams are blocked
assign req_need_byps      = (s2_byps_idx_hit | next_idx_hit) & bypass_request ;
//Only the block being delivered can be bypassed.
assign s2_byps_idx_is_equal = bypass_request ? s2_dreq.idx[ICACHE_INDEX_WIDTH-1:ICACHE_OFFSET] == idx_q[ICACHE_INDEX_WIDTH-1:ICACHE_OFFSET] : 1'b0 ;
assign s2_byps_tag_is_equal = bypass_request ? tresp_q.ppn == tag_q : 1'b0 ; 
assign s2_byps_idx_hit      = s2_byps_idx_is_equal & s2_byps_tag_is_equal ;
//Request to next chunck, we can bypassed next chunck
assign next_idx_is_equal  = frsp_q.valid |bypass_request ? s2_dreq.idx[ICACHE_INDEX_WIDTH-1:ICACHE_OFFSET] == {idx_q[ICACHE_INDEX_WIDTH-1:ICACHE_OFFSET+2],next_beatid} : 1'b0 ;
assign next_idx_hit       = next_idx_is_equal & s2_byps_tag_is_equal ;
//
assign unprocessable_request = bypass_request &~ s2_byps_idx_hit &~ next_idx_hit ;

always_comb begin
    if(frsp_q.valid | bypass_request) begin
        case(idx_q[ICACHE_OFFSET+1:ICACHE_OFFSET]) 
            2'b00:next_beatid=2'b01;
            2'b01:next_beatid=2'b10;
            2'b10:next_beatid=2'b11;
            2'b11:next_beatid=2'b11;
        endcase
    end
    else next_beatid=2'b00;
end

// We save the next chunck after chunck bypassed to have it available while the
// sram is blocked. 
assign next_beatid_sel    = next_beatid == frsp_q.beat & block_sram ;
assign next_beatid_valid  = block_sram & frsp_q.valid & next_beatid_sel ;
//------------------

// Response to core 
assign dresp_o.valid = (hit & s2_reqv_nobyps) | beat_bypass_enable | req_need_byps ;       
assign dresp_o.data  = (beat_bypass_enable) ? frsp_q.data : 
                       (req_need_byps)      ? cline_bypassed_d : 
                                              data_rd_mem;
assign dresp_o.vaddr = s2_reqv_nobyps ? {vpn_q,idx_q} : {vpn_q,s2_dreq.idx} ;
assign dresp_o.xcpt  = tresp_q.xcpt & s2_reqv_nobyps;
assign dresp_o.ready = (s2_hit_or_xcpt | beat_bypass_enable |~ s2_reqv_nobyps) & s3_ready &~ s2_flush &~ unprocessable_request &~ replay_from_s3 ;

icache_checker ichecker(
    .tag_i       ( tag_d          ),    
    .val_bit_i   ( way_valid_bits ),    
    .rd_tag_i    ( way_tags_rd    ),    
    .rd_data_i   ( cline_data_rd  ),    
    .req_valid_i ( s2_reqv_nobyps ),
    .hit_o       ( hit            ),    
    .data_o      ( data_rd_mem    )     
);                                              

assign ctrl_to_s3.valid = s2_reqv_nobyps & (tresp_q.miss |~ hit) 
                          &~ s2_flush_or_kill &~ tresp_q.xcpt ;

assign ctrl_to_s3.tlbmiss    = tresp_q.miss      ;
assign ctrl_to_s3.xcpt       = tresp_q.xcpt      ;
assign ctrl_to_s3.dmiss      = ~s2_hit_or_xcpt   ;
assign ctrl_to_s3.flush_kill = s2_flush_or_kill  ;
//assign ctrl_to_s3.unp_req    = unprocessable_request ;

//--------------------------------------------------------------
//                      Stage 3
//--------------------------------------------------------------
logic unp_req_d, unp_req_q  ;

// Filling request.
assign s3_freq.paddr = {tag_d,idx_q[ICACHE_INDEX_WIDTH-1:ICACHE_OFFSET+2]};
assign s3_freq.valid = s3_ctrl.valid & s3_ctrl.dmiss &~ s3_ctrl.tlbmiss;


icache_ctrl  icache_ctrl (
    .clk_i                   ( clk_i                       ),
    .rstn_i                  ( rstn_i                      ),
    .ctrl_i                  ( s3_ctrl                     ),
    .flush_i                 ( /*flush_q*/                 ),
    .block_sram_o            ( block_sram                  ),
    .cache_wr_ena_o          ( cache_wr_ena                ),
    .req_valid_i             ( /*valid_ireq_q */           ),
    .kill_i                  ( /*ireq_kill_q*/                 ),
    .kill_d                  ( dreq_i.kill                 ),
    .ready_o                 ( s3_ready                    ),
    .tlb_miss_i              ( /*tresp_q.miss*/                ),
    .ptw_valid_i             ( tresp_q.ptw_v               ),
    .xcpt_valid_i            ( /*tresp_q.xcpt*/                ),
    .treq_valid_o            ( /*treq_valid*/                  ),
    .fill_done_i             ( fill_rsp_done               ),
    .fill_beat_valid_i       ( frsp_q.valid                ),
    .fill_sent_ack_i         ( fill_req_infly_d            ),
    .unp_req_i               ( unp_req_q                   ),
    .miss_o                  ( imiss_time_pmu_o            ),            
    .miss_kill_o             ( imiss_kill_pmu_o            ),
    .replay_valid_o          ( replay_valid                )          
);                                                               



// Filling request in fly.
assign fill_req_infly_d = freq_o.valid | (fill_req_infly_q & ~fill_rsp_done);

//--------------------------------------------------------------
//                      Internal Registers
//--------------------------------------------------------------
assign vpn_d = (s1_reqv_nobyps) ? dreq_i.vpn : vpn_q;
assign idx_d = (s1_reqv_nobyps) ? dreq_i.idx : (next_idx_hit) ? s2_dreq.idx : idx_q;
assign tag_d = (s2_reqv_nobyps &~ tresp_q.miss &~ block_sram) ? tresp_q.ppn : tag_q ;  
assign cline_bypassed_d   = beat_bypass_enable ? frsp_q.data : (next_idx_hit) ? pending_tobypsed_q : cline_bypassed_q ;
assign pending_tobypsed_d = next_beatid_valid ? frsp_q.data : pending_tobypsed_q ;
assign unp_req_d = unprocessable_request ? 1'b1 : (replay_valid) ? 1'b0 : unp_req_q ;
//--------------------------------------------------------------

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
    .cmp_enable_d            ( 1'b0                  ),
    .cmp_enable_q            ( /*cmp_enable_q*/                ),
    .valid_ireq_d            ( /*valid_ireq_d*/                ),
    .valid_ireq_q            ( /*valid_ireq_q*/                ),
    .ireq_kill_d             ( dreq_i.kill                 ),
    .ireq_kill_q             ( s2_kill                     ),
    .ifill_process_started_d ( 1'b0       ),
    .ifill_process_started_q ( ifill_process_started_q     ),
    .mmu_tresp_d             ( tresp_i                     ),
    .mmu_tresp_q             ( tresp_q                     ),
    .cache_enable_d          ( fill_req_infly_d            ),
    .cache_enable_q          ( fill_req_infly_q            )       
);

always_ff @(posedge clk_i or negedge rstn_i) begin
    if(!rstn_i) begin
        s2_dreq             <= '0   ;
        s3_ctrl             <= '0   ;
        freq_o              <= '0   ;
        frsp_q              <= '0   ;
        cline_bypassed_q    <= '0   ;
        s2_reqv_nobyps      <= '0   ;
        pending_tobypsed_q  <= '0   ;
        unp_req_q           <= '0   ;
        replay_from_s3      <= '0   ;       
    end
    else begin
        // to stage 2 from stage 1                           
        s2_dreq             <= dreq_i               ;
        s2_reqv_nobyps      <= s1_reqv_nobyps       ;
        // to stage 3 from stage 2                                                
        s3_ctrl             <= ctrl_to_s3           ;
        // to stage 1 from stage 3
        replay_from_s3      <= replay_valid         ;       
        // input and outputs L2                         
        freq_o              <= s3_freq              ;
        frsp_q              <= fresp_i              ;
        //internal reg
        cline_bypassed_q    <= cline_bypassed_d     ;
        pending_tobypsed_q  <= pending_tobypsed_d   ;
        unp_req_q           <= unp_req_d            ; 
    end
end


endmodule
