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

frsp_t        frsp_q, fresp_to_mem_d, fresp_to_pre_d, fresp_to_pre_q ;
dreq_t        s2_dreq, dreq_d, dreq_q ;  
ctrls3_t      ctrl_to_s3, s3_ctrl ;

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
logic ifill_process_started_d   ;
logic ifill_process_started_q   ;
logic tag_we                    ;
logic fill_rsp_done             ;
logic first_beat                ;
logic final_beat                ;
logic s3_ready                  ;
logic block_sram                ;
logic lfsr_valid                ;

//--------------------------------------------------------------
//                      Stage 1
//--------------------------------------------------------------
nway_t data_req_valid, wr_req_valid, tag_req_valid  ;
logic s1_new_request   ;
logic s1_reqin_reg_ena ; 

assign s1_new_request   = dreq_i.valid | replay_from_s3  ;
assign s1_reqv_nobyps   = s1_new_request &~ block_sram   ;
assign s1_reqin_reg_ena = dreq_i.valid &~ block_sram     ;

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
assign valid_bit = cache_wr_ena & fill_rsp_done &~ s3_ctrl.flush ;  

icache_replace_unit replace_unit(
    .clk_i                   ( clk_i                 ),
    .rstn_i                  ( rstn_i                ),
    .lfsr_valid_i            ( lfsr_valid            ),
    .cache_rd_ena_i          ( s1_reqv_nobyps        ),
    .cache_wr_ena_i          ( cache_wr_ena          ),
    .way_valid_bits_i        ( way_valid_bits        ),
    .valid_beat_i            ( frsp_q.valid          ),
    .cmp_en_q                ( s2_reqv_nobyps        ),
    .data_way_req_o          ( wr_req_valid          )
);                                                               

data_sram _data_sram_(
    .clk_i          ( clk_i          ),
    .req_i          ( data_req_valid ),
    .we_i           ( cache_wr_ena   ),
    .data_i         ( frsp_q.data    ),
    .addr_i         ( vaddr_index    ),
    .data_o         ( cline_data_rd  ) 
);
     
tag_sram _tag_sram_(
    .clk_i      ( clk_i                          ),  
    .rstn_i     ( rstn_i                         ),  
    .req_i      ( tag_req_valid                  ),  
    .we_i       ( valid_bit                      ),  
    .vbit_i     ( valid_bit                      ),  
    .flush_i    ( flush_i                        ),  
    .data_i     ( tag_q                          ),  
    .addr_i     ( vaddr_index[RAM_IDX_WIDTH-1:2] ),  
    .data_o     ( way_tags_rd                    ),  
    .vbit_o     ( way_valid_bits                 )   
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
    .fresp_i                   ( frsp_q                          ) ,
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

assign s3_freq_valid = s3_ctrl.valid & s3_ctrl.dmiss &~ s3_ctrl.tlbmiss;
assign s3_freq_paddr = {tag_d,idx_q[ICACHE_INDEX_WIDTH-1:ICACHE_OFFSET+2]};

icache_ctrl  icache_ctrl (
    .clk_i                   ( clk_i             ),
    .rstn_i                  ( rstn_i            ),
    .ctrl_i                  ( s3_ctrl           ),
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
    .fill_beat_valid_i       ( frsp_q.valid      ),
    .fill_sent_ack_i         ( fill_req_infly_d  ),
    .unp_req_i               ( dreq_d.valid      ),
    .miss_o                  ( imiss_time_pmu_o  ),            
    .miss_kill_o             ( imiss_kill_pmu_o  ),
    .replay_valid_o          ( replay_valid      ),          
    .lfsr_valid_o            ( lfsr_valid        )          
);                                                               

//------------ PRE-Fetch mechanism
freq_status_t [FSTATUS_SIZE-1:0] fstatus_d, fstatus_q ;
datablock_t tmp_datablock_d,tmp_datablock_q ;
paddr_t     tmp_datablock_paddr_d, tmp_datablock_paddr_q;

logic fstatus_free    ;
logic a_pref_is_infly ;
logic prefetch_done   ;
logic isnt_prefetched ;
logic isnt_infly      ;
logic fill_req_valid  ;

paddr_t      next_block_addr  ; 
nfstatus_t   fstatus_bussy    ;
nfstatus_t   fstatus_req      ;
nfstatus_t   fstatus_sel_oh   ;
nfstatus_t   fstatus_sel_zero ;
nfstatus_t   fresp_ready      ;
nfstatus_t   prefet_ready     ;
nfstatus_t   prefet_infly     ;
nfstatus_t   clean_fsts       ;
nfstatus_t   miss_isnt_infly  ;
idxfstatus_t fstatus_sel      ;
idxfstatus_t prefet_sel       ;

assign next_block_addr = freq_o.paddr + 'h1 ;
assign fstatus_sel_zero = 'h1 ; 

// find a free fstatus register
icache_tzc #(
    .ARRAY_SIZE ( FSTATUS_SIZE ),
    .array_t    ( nfstatus_t   ),
    .idx_t      ( idxfstatus_t )
) tzc_req (
    .in_i           ( ~fstatus_bussy ),
    .sel_o          ( fstatus_sel   ),
    .empty_o        ( fstatus_free  )
);

// find metadata of the prefetch request
icache_tzc #(
    .ARRAY_SIZE ( FSTATUS_SIZE ),
    .array_t    ( nfstatus_t   ),
    .idx_t      ( idxfstatus_t )
) tzc_prefetch (
    .in_i           ( prefet_ready  ),
    .sel_o          ( prefet_sel    ),
    .empty_o        ( )
);

// translate to Onehot
always_comb begin
   fstatus_sel_oh = '0;
   fstatus_sel_oh[fstatus_sel] = 1'b1; 
end

assign a_pref_is_infly    = |prefet_infly  ;
assign prefetch_req_valid = ~&fstatus_bussy & freq_o.valid &~ a_pref_is_infly ;

for (genvar i = 0; i < FSTATUS_SIZE; i++) begin : fstatus_fill
    // fstatus control
    assign fstatus_bussy[i] = fstatus_q[i].valid | fstatus_q[i].infly                                       ;
    assign fstatus_req[i]   = s3_freq.valid ? fstatus_free ? fstatus_sel_zero[i] : fstatus_sel_oh[i] : '0   ; 
    assign prefet_infly[i]  = fstatus_q[i].prefetch ;    
    assign fresp_ready[i]   = fill_rsp_done & fstatus_q[i].id == frsp_q.id         & fstatus_q[i].infly &~ fstatus_q[i].prefetch ; 
    assign prefet_ready[i]  = prefetch_done & fstatus_q[i].id == fresp_to_pre_q.id & fstatus_q[i].infly &  fstatus_q[i].prefetch ;
    assign clean_fsts[i]    = prefet_ready[i] | fresp_ready[i] ;
    assign miss_isnt_infly[i] = s3_freq_valid &~ fstatus_q[i].infly & s3_freq_paddr != fstatus_q[i].paddr ;
    //fstatus update
    assign fstatus_d[i].valid    = fstatus_req[i] ? s3_freq.valid    : clean_fsts[i] ? 1'b0 : fstatus_q[i].valid     ; 
    assign fstatus_d[i].paddr    = fstatus_req[i] ? s3_freq.paddr    : fstatus_q[i].paddr                            ; 
    assign fstatus_d[i].id       = fstatus_req[i] ? s3_freq.id       : fstatus_q[i].id                               ; 
    assign fstatus_d[i].prefetch = fstatus_req[i] ? s3_freq.prefetch : clean_fsts[i] ? 1'b0 : fstatus_q[i].prefetch  ;  
    assign fstatus_d[i].infly    = fstatus_req[i] ? s3_freq.valid    : clean_fsts[i] ? 1'b0 : fstatus_q[i].infly     ;
end

// The delivery of the prefeched memory block has finished.
assign prefetch_done = fresp_to_pre_q.valid & (&fresp_to_pre_q.beat);

//tmp buffer
for (genvar i = 0; i < NCHUNKS; i++) begin : tmp_buffer
    assign tmp_datablock_d[i] = fresp_to_pre_q.valid & fresp_to_pre_q.beat == i ? fresp_to_pre_q.data : tmp_datablock_q[i] ;
end

assign tmp_datablock_paddr_d = prefetch_done ? fstatus_q[prefet_sel].paddr : tmp_datablock_paddr_q ; 

// The requested paddr is not allocated in the tmp buffer by a prefetch request.
assign isnt_prefetched = s3_freq_valid & s3_freq_paddr != tmp_datablock_paddr_q ;
// The request is not infly
assign isnt_infly      = &miss_isnt_infly;
// Fill request valid for a miss data to L2 cache
assign fill_req_valid = isnt_prefetched & isnt_infly ;  

//------------------------------ endmodule

// Filling request.
assign s3_freq.valid    = fill_req_valid | prefetch_req_valid ;
assign s3_freq.paddr    = prefetch_req_valid ? next_block_addr : s3_freq_paddr ; 
assign s3_freq.id       = fstatus_free ? '0 : fstatus_sel;
assign s3_freq.prefetch = prefetch_req_valid ;


//--------------------------------------------------------------
//                      Internal Registers
//--------------------------------------------------------------
assign vpn_d  = s1_reqin_reg_ena ? dreq_i.vpn : replay_from_s3 ? dreq_q.vpn : vpn_q;
assign idx_d  = s1_reqin_reg_ena ? dreq_i.idx : replay_from_s3 ? dreq_q.idx : bypass.next_beat_ena ? s2_dreq.idx : idx_q ;
assign tag_d  = (s2_reqv_nobyps &~ tresp_q.miss &~ block_sram) ? tresp_q.ppn : tag_q ;  
assign dreq_d = bypass.unp_req ? s2_dreq : replay_from_s3 ? '0 : dreq_q ;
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
    .cache_enable_d          ( /*fill_req_infly_d*/        ),
    .cache_enable_q          ( /*fill_req_infly_q*/        )       
);

// Input from L2 selection
assign fresp_to_mem_d = ~fstatus_q[fresp_i.id].prefetch ? fresp_i : '0 ; 
assign fresp_to_pre_d =  fstatus_q[fresp_i.id].prefetch ? fresp_i : '0 ; 

always_ff @(posedge clk_i or negedge rstn_i) begin
    if(!rstn_i) begin
        s2_dreq         <= '0   ;
        s3_ctrl         <= '0   ;
        freq_o          <= '0   ;
        frsp_q          <= '0   ;
        s2_reqv_nobyps  <= '0   ;
        dreq_q          <= '0   ;
        replay_from_s3  <= '0   ;       
        fstatus_q       <= '0   ; 
        fresp_to_pre_q  <= '0   ;
        tmp_datablock_q <= '0   ;
        tmp_datablock_paddr_q <= '0 ;
    end
    else begin
        // to stage 2 from stage 1                           
        s2_dreq             <= dreq_i          ;
        s2_reqv_nobyps      <= s1_reqv_nobyps  ;
        // to stage 3 from stage 2                                           
        s3_ctrl             <= ctrl_to_s3      ;
        // to stage 1 from stage 3                 
        replay_from_s3      <= replay_valid    ;       
        // input and outputs L2                    
        freq_o              <= s3_freq         ;
        frsp_q              <= fresp_to_mem_d  ;
        fresp_to_pre_q      <= fresp_to_pre_d  ;
        //internal reg                                 
        dreq_q              <= dreq_d          ;
        fstatus_q           <= fstatus_d       ; 
        tmp_datablock_q     <= tmp_datablock_d ;
        tmp_datablock_paddr_q <= tmp_datablock_paddr_d;
    end
end


endmodule
