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

module top_icache 
import drac_icache_pkg::*;
(
    input  logic    clk_i              ,  
    input  logic    rstn_i             ,  
    input  logic    flush_i            , //TODO: move to dreq 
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
datidx_t      data_index         ; 
tagidx_t      tag_index          ;    
nway_t        way_valid_bits     ;      
idx_t         idx_d              ;
idx_t         idx_q              ;
vpn_t         vpn_d              ;
vpn_t         vpn_q              ;
trsp_t        tresp_q            ; 
rdtagport_t   way_tags_rd        ;
rdclineport_t cline_data_rd      ;
freq_t        s3_freq            ;
preq_t        prefetch_req       ;      
idxfstatus_t  req_id_sel         ;

frsp_t        prefetch_mblock_rsp ;
frsp_t        frsp_q, frsp_mem, fresp_to_mem_d, fresp_to_pre_d, fresp_to_pre_q ;
dreq_t        s2_dreq, dreq_d, dreq_q ;  
ctrls3_t      ctrl_to_s3, s3_ctrl ;

freq_status_t [FSTATUS_SIZE-1:0] fstatus ;

logic s1_reqv_nobyps      ;
logic s2_reqv_nobyps      ;
logic s2_hit_or_xcpt      ;
logic s2_flush_or_kill    ;
logic s2_kill             ;
logic s2_flush            ;
logic hit                 ;
logic replay_valid        ;
logic replay_from_s3      ;
logic cache_wr_ena        ;
logic req_valid           ;
logic cmp_enable          ;
logic cmp_enable_q        ;
logic valid_bit           ;
logic tag_we              ;
logic fill_rsp_done       ;
logic first_beat          ;
logic final_beat          ;
logic s3_ready            ;
logic block_sram          ;
logic lfsr_valid          ;
logic req_isnt_prefetched ;
logic req_isnt_infly      ;
logic fill_req_grant      ;
logic prefetch_req_grant  ;

`ifdef PITON_LAGARTO_TILE         
    logic ctrl_noc_ack ;
`endif 

//--------------------------------------------------------------
//                      Stage 1
//--------------------------------------------------------------
nway_t data_req_valid, wr_req_valid, tag_req_valid  ;
logic s1_new_request   ;
logic s1_reqin_reg_ena ; 

assign s1_new_request   = dreq_i.valid | replay_from_s3  ; //TODO: nombres mas
assign s1_reqv_nobyps   = s1_new_request &~ block_sram   ; // intuitivos
assign s1_reqin_reg_ena = dreq_i.valid &~ block_sram     ;

// Address translation request                                
assign treq_o.vpn   = vpn_d          ;
assign treq_o.valid = s1_new_request ;

// Data and Tag SRAM index.
// Data sram works as a cache with 64-byte block.
assign data_index = idx_d[INDEX_WIDTH-1:SLINE_OFFSET];
assign tag_index  = idx_d[INDEX_WIDTH-1:BLOCK_OFFSET];

// The delivery of the memory block has finished.
assign final_beat       = ( &frsp_mem.beat) & frsp_mem.valid ;
assign fill_rsp_done    = frsp_mem.valid & final_beat;

// data and tag read/writes - valid request for each way 
assign data_req_valid = (s1_reqv_nobyps) ? '1 : wr_req_valid ;
assign tag_req_valid  = (s1_reqv_nobyps) ? '1 : (valid_bit) ? wr_req_valid : '0 ;
assign valid_bit = cache_wr_ena & fill_rsp_done &~ s3_ctrl.flush ;  

icache_replace_unit replace_unit(
    .clk_i                   ( clk_i                 ),
    .rstn_i                  ( rstn_i                ),
    .lfsr_valid_i            ( lfsr_valid            ),
    .cache_rd_ena_i          ( s1_reqv_nobyps        ),
    .cache_wr_ena_i          ( cache_wr_ena          ),
    .way_valid_bits_i        ( way_valid_bits        ),
    .valid_beat_i            ( frsp_mem.valid        ),
    .cmp_en_q                ( s2_reqv_nobyps        ),
    .data_way_req_o          ( wr_req_valid          )
);                                                               

data_sram _data_sram_(
    .clk_i          ( clk_i          ),
    .req_i          ( data_req_valid ),
    .we_i           ( cache_wr_ena   ),
    .data_i         ( frsp_mem.data  ),
    .addr_i         ( data_index    ),
    .data_o         ( cline_data_rd  ) 
);
     
tag_sram _tag_sram_(
    .clk_i      ( clk_i          ),  
    .rstn_i     ( rstn_i         ),  
    .req_i      ( tag_req_valid  ),  
    .we_i       ( valid_bit      ),  
    .vbit_i     ( valid_bit      ),  
    .flush_i    ( flush_i        ),  
    .data_i     ( tag_q          ),  
    .addr_i     ( tag_index      ),  
    .data_o     ( way_tags_rd    ),  
    .vbit_o     ( way_valid_bits )   
);

//--------------------------------------------------------------
//                      Stage 2
//--------------------------------------------------------------
logic beatid_sel        ;
logic next_beatid_sel   ;
logic next_beatid_valid ;
logic next_idx_is_equal   ;

logic [1:0] next_beatid ;

cline_t  data_rd_mem ;
bypass_t bypass      ;

// because the tlb could response with a xcpt
assign s2_hit_or_xcpt   = hit | tresp_q.xcpt; 
assign s2_flush_or_kill = s2_flush | s2_kill; 

// Response to core 
assign dresp_o.valid = (hit & s2_reqv_nobyps) | bypass.grnt ;       
assign dresp_o.data  = bypass.grnt ? bypass.data : data_rd_mem;
assign dresp_o.vaddr = bypass.beat_byps ? {vpn_q,idx_q} : {vpn_q,s2_dreq.idx} ;
assign dresp_o.xcpt  = tresp_q.xcpt & s2_reqv_nobyps;
assign dresp_o.ready =    (~s2_dreq.valid & s3_ready &~ block_sram) 
                        | ( s2_dreq.valid & (bypass.grnt | hit)) 
                        | (~s2_dreq.valid & s3_ready & block_sram & bypass.grnt) ;

icache_checker ichecker(
    .tag_i       ( tag_d          ),    
    .val_bit_i   ( way_valid_bits ),    
    .rd_tag_i    ( way_tags_rd    ),    
    .rd_data_i   ( cline_data_rd  ),    
    .req_valid_i ( s2_reqv_nobyps ),
    .hit_o       ( hit            ),    
    .data_o      ( data_rd_mem    )     
);                                              

data_bypass _bypass_ (
    .clk_i      ( clk_i ), .rstn_i ( rstn_i ),  
    .bypass_request_i          ( s2_dreq.valid &~ s2_reqv_nobyps ) ,
    .fresp_i                   ( frsp_mem                        ) ,
    .bypass_enable_i           ( block_sram                      ) ,
    .dreq_idx_i                ( s2_dreq.idx                     ) ,
    .idx_reg_i                 ( idx_q                           ) ,
    .req_ppn_i                 ( tresp_q.ppn                     ) ,
    .tag_reg_i                 ( tag_q                           ) ,
    .bypass_o                  ( bypass                          )
);

assign ctrl_to_s3.valid = s2_reqv_nobyps & (tresp_q.miss |~ hit) &~ s2_flush &~ tresp_q.xcpt ;
assign ctrl_to_s3.tlbmiss    = tresp_q.miss      ;
assign ctrl_to_s3.xcpt       = tresp_q.xcpt      ;
assign ctrl_to_s3.dmiss      = ~s2_hit_or_xcpt   ;
assign ctrl_to_s3.flush_kill = s2_flush_or_kill  ;
assign ctrl_to_s3.kill       = s2_kill           ;
assign ctrl_to_s3.flush      = s2_flush          ;

//--------------------------------------------------------------
//                      Stage 3
//--------------------------------------------------------------
logic s3_freq_valid ;

paddr_t s3_freq_paddr ; 

// first we ask to the prefech module
assign s3_freq_valid = s3_ctrl.valid & s3_ctrl.dmiss &~ s3_ctrl.tlbmiss;

`ifdef PITON_LAGARTO_TILE         
    assign s3_freq_paddr = {tag_d,idx_q[INDEX_WIDTH-1:BLOCK_OFFSET],5'b0};
`else             
    assign s3_freq_paddr = {tag_d,idx_q[INDEX_WIDTH-1:BLOCK_OFFSET]};
`endif 


// Filling request to L2
`ifdef PITON_LAGARTO_TILE         
    assign s3_freq.valid    = fill_req_grant | prefetch_req.valid_grant ;
`else             
    assign s3_freq.valid    = fill_req_grant | prefetch_req_grant       ;
`endif 
assign s3_freq.paddr    = prefetch_req.valid_grant ? prefetch_req.paddr : s3_freq_paddr ; 
assign s3_freq.id       = req_id_sel                                                    ;
assign s3_freq.prefetch = prefetch_req.valid_grant                                      ;

icache_ctrl  icache_ctrl (
    .clk_i                   ( clk_i             ),
    .rstn_i                  ( rstn_i            ),
    .ctrl_i                  ( s3_ctrl           ),
`ifdef PITON_LAGARTO_TILE         
    .fill_req_ack_i          ( fresp_i.req_ack   ),
    .ctrl_noc_ack_o          ( ctrl_noc_ack      ), 
`endif 
    .fill_req_ready_i        ( req_isnt_prefetched & req_isnt_infly ),
    .prefetch_req_ready_i    ( prefetch_req.valid                   ),
    .flush_i                 ( /*flush_q*/       ),
    .block_sram_o            ( block_sram        ),
    .cache_wr_ena_o          ( cache_wr_ena      ),
    .req_valid_i             ( /*valid_ireq_q */ ),
    .kill_i                  ( /*ireq_kill_q*/       ),
    .kill_d                  ( dreq_i.kill       ),
    .ready_o                 ( s3_ready          ),
    .tlb_miss_i              ( /*tresp_q.miss*/      ),
    .ptw_valid_i             ( tresp_q.ptw_v     ),
    .xcpt_valid_i            ( /*tresp_q.xcpt*/      ),
    .treq_valid_o            ( /*treq_valid*/        ),
    .fill_done_i             ( fill_rsp_done     ),
    .fill_beat_valid_i       ( frsp_mem.valid    ),
    .fill_sent_ack_i         ( fill_req_infly_d  ),
    .fill_req_grant_o        ( fill_req_grant   ),
    .prefetch_req_grant_o    ( prefetch_req_grant   ),
    .unp_req_i               ( dreq_d.valid      ),
    .miss_o                  ( imiss_time_pmu_o  ),            
    .miss_kill_o             ( imiss_kill_pmu_o  ),
    .replay_valid_o          ( replay_valid      ),          
    .lfsr_valid_o            ( lfsr_valid        )          
);                                                               

prefetch __prefetch__ (
    .clk_i ( clk_i ), .rstn_i ( rstn_i )  ,
    .s3_freq_i              ( s3_freq               ) ,
`ifdef PITON_LAGARTO_TILE         
    .pfill_req_ack_i        ( fresp_i.req_ack   ),
    .noc_ack_i              ( ctrl_noc_ack          ) ,
    .req_grant_i            ( prefetch_req_grant    ) , 
`endif 
    .freq_done_valid_i      ( freq_o.valid          ) , 
    .freq_done_paddr_i      ( freq_o.paddr          ) , 
    .fresp_pref_i           ( fresp_to_pre_q        ) ,
    .prefetch_req_o         ( prefetch_req          ) , 
    .req_id_sel_o           ( req_id_sel            ) ,
    .alloc_verify_valid_i   ( s3_freq_valid         ) , 
    .alloc_verify_paddr_i   ( s3_freq_paddr         ) ,
    .req_isnt_prefetched_o  ( req_isnt_prefetched   ) ,
    .req_isnt_infly_o       ( req_isnt_infly        ) ,
    .fill_mem_done_i        ( fill_rsp_done         ) ,
    .fill_mem_id_i          ( frsp_mem.id           ) ,
    .prefetch_mblock_rsp_o  ( prefetch_mblock_rsp   ),
    .fstatus_o              ( fstatus               )  
);

assign frsp_mem = prefetch_mblock_rsp.valid ? prefetch_mblock_rsp : frsp_q ; 

//--------------------------------------------------------------
//                      Stage 4
//--------------------------------------------------------------
// Input from L2 selection
assign fresp_to_mem_d = ~fstatus[fresp_i.id].prefetch ? fresp_i : '0 ; 
assign fresp_to_pre_d =  fstatus[fresp_i.id].prefetch ? fresp_i : '0 ; 

//--------------------------------------------------------------
//                      Internal Registers
//--------------------------------------------------------------
assign vpn_d  = s1_reqin_reg_ena ? dreq_i.vpn : replay_from_s3 ? dreq_q.vpn : vpn_q;
assign idx_d  = s1_reqin_reg_ena ? dreq_i.idx : replay_from_s3 ? dreq_q.idx : bypass.next_beat_ena ? s2_dreq.idx : idx_q ;
assign tag_d  = (s2_reqv_nobyps &~ tresp_q.miss &~ block_sram) ? tresp_q.ppn : tag_q ;  
assign dreq_d = bypass.unp_req ? s2_dreq : replay_from_s3 ? '0 : dreq_q ;

// reg_ff_d #(data_type_t) name (clock,rstn,d,q);
reg_ff_d #(dreq_t) ff_reg_dreq (clk_i, rstn_i, dreq_d, dreq_q);
reg_ff_d #(tag_t)  ff_reg_tag  (clk_i, rstn_i, tag_d , tag_q );
reg_ff_d #(idx_t)  ff_reg_idx  (clk_i, rstn_i, idx_d , idx_q );
reg_ff_d #(vpn_t)  ff_reg_vpn  (clk_i, rstn_i, vpn_d , vpn_q );

//--------------------------------------------------------------
//                      FF Registers
//--------------------------------------------------------------
// reg_ff_d #(data_type_t) name (clock,rstn,d,q);
// stage 1 -> stage 2
reg_ff_d #(dreq_t) ff_dreq (clk_i, rstn_i, dreq_i        , s2_dreq       );
reg_ff_d #(logic)  ff_reqv (clk_i, rstn_i, s1_reqv_nobyps, s2_reqv_nobyps);
reg_ff_d #(logic)  ff_flus (clk_i, rstn_i, flush_i       , s2_flush      );
reg_ff_d #(logic)  ff_kill (clk_i, rstn_i, dreq_i.kill   , s2_kill       );
reg_ff_d #(trsp_t) ff_trsp (clk_i, rstn_i, tresp_i       , tresp_q       );
// stage 2 -> stage 3
reg_ff_d #(ctrls3_t) ff_ctrl3 (clk_i, rstn_i, ctrl_to_s3, s3_ctrl);
// stage 3 -> stage 4
reg_ff_d #(freq_t) ff_freq (clk_i, rstn_i, s3_freq     , freq_o        );
reg_ff_d #(logic)  ff_repl (clk_i, rstn_i, replay_valid, replay_from_s3);
// inputs from L2
reg_ff_d #(frsp_t) ff_frsp0 (clk_i, rstn_i, fresp_to_mem_d, frsp_q        );
reg_ff_d #(frsp_t) ff_frsp1 (clk_i, rstn_i, fresp_to_pre_d, fresp_to_pre_q);

endmodule
