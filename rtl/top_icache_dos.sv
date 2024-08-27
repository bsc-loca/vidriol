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
 *  *******    | Joaquín B.|        | 
 * -----------------------------------------------
 */

module top_icache_dos
import drac_icache_pkg::*;
(
    input  logic    clk_i              ,  
    input  logic    rstn_i             ,  
    // core interface                              
    input  dreq_t   dreq_i             ,  
    output drsp_t   dresp_o            ,  
    // mmu interface                       
    input  trsp_t   tresp_i            , 
    output treq_t   treq_o             , 
    // L2 interface                            
    input  frsp_t   fresp_i            ,
    output freq_t   freq_o             
);

idx_t         sram_index         ; 
nway_t        way_valid_bits     ;      
trsp_t        tresp_s2, tresp_s3 ; 
rdtagport_t   way_tags_rd        ;
rdclineport_t cline_data_rd      ;
freq_t        s3_freq            ;
preq_t        prefetch_req       ;      
idxfstatus_t  req_id_sel         ;

// Internal Registers
vaddr_t vaddr_q                 ;
tag_t   tag_d, tag_q            ;  
dreq_t  s2_dreq, dreq_d, dreq_q ;  



frsp_t   prefetch_mblock_rsp ;
frsp_t   frsp_q, frsp_mem, fresp_to_mem_d, fresp_to_pre_d, fresp_to_pre_q ;
ctrls3_t ctrl_to_s3, s3_ctrl ;
ctrl_t   control ;

freq_status_t [FSTATUS_SIZE-1:0] fstatus ;
logic         [FSTATUS_SIZE-1:0] fstatus_prefetch;
logic         [FSTATUS_SIZE-1:0] fstatus_valid;

logic s1_reqv_nobyps      ;
logic s2_reqv_nobyps      ;
logic s2_hit_or_xcpt      ;
logic s2_flush_or_kill    ;
logic s2_kill             ;
logic s2_flush            ;
logic s3_flush            ;
logic hit_aux             ;
logic hit                 ;
logic replay_valid        ;
logic req_valid           ;
logic cmp_enable          ;
logic cmp_enable_q        ;
logic valid_bit           ;
logic tag_we              ;
logic first_beat          ;
logic final_beat          ;
logic block_sram          ;
logic lfsr_valid          ;
logic req_isnt_prefetched ;
logic req_isnt_infly      ;
logic freq_gnt_to_prefetch;
logic pfreq_gnt_to_prefetch;
paddr_t s4_freq_paddr;
logic s4_freq_valid;
logic tmp_full;
logic bad_prediction;
logic pfreq_is_in_tmp;
logic dmiss_paddr_is_being_requestedd, dmiss_paddr_is_being_requested_q;
logic replay_alloc_verify_valid;
logic frespi_noc_ack_q;
logic tmp_hit;
logic prefetch_valid;
idxfstatus_t prefet_sel;

nfstatus_t prefetch_infly, address_infly;
//--------------------------------------------------------------
//                      Stage 1
//--------------------------------------------------------------
nway_t data_req_valid, wr_req_valid, tag_req_valid  ;
logic s1_new_request   ;
logic s1_reqin_reg_ena ; 
logic dreq_address_is_fresp_d, dreq_address_is_fresp_q;

assign s1_new_request   = dreq_i.valid | replay_valid; //TODO: nombres mas //new_req_bypassed_tos2
assign s1_reqv_nobyps   = s1_new_request &~ block_sram   ; // intuitivos
assign s1_reqin_reg_ena = dreq_i.valid &~ block_sram     ;

//registrar block_sram a s2
//cambiar nombre

// Address translation request 

vpn_t vpn_aux;
idx_t idx_aux;

reg_ff_sr #(vpn_t) vpn_aux_ff (clk_i, rstn_i,
    s1_new_request, //set //Myb dreq_i.valid
    '0, //clear
    dreq_i.vaddr [VADDR_SIZE-1:PAGE_OFFSET], vpn_aux); 

reg_ff_sr #(idx_t) idx_aux_ff (clk_i, rstn_i,
    s1_new_request, //set //Myb dreq_i.valid
    '0, //clear
    dreq_i.vaddr [INDEX_END-1:BLOCK_OFFSET], idx_aux); 

assign treq_o.vpn   = dreq_i.valid? dreq_i.vaddr [VADDR_SIZE-1:PAGE_OFFSET] : vpn_aux ;
assign treq_o.valid = s1_new_request ;

// Data and Tag SRAM index.
// Assuming when we replay the SRAMs are not written
assign sram_index = replay_valid ? idx_aux : control.wr ? vaddr_q[INDEX_END-1:BLOCK_OFFSET]: dreq_i.vaddr[INDEX_END-1:BLOCK_OFFSET];

// data and tag read/writes - valid request for each way 
assign data_req_valid = (s1_reqv_nobyps) ? '1 : wr_req_valid ;
assign tag_req_valid  = (s1_reqv_nobyps) ? '1 : wr_req_valid ;
assign valid_bit      = control.wr &~ s3_ctrl.flush          ;  

icache_replace_unit replace_unit(
    .clk_i                   ( clk_i          ),
    .rstn_i                  ( rstn_i         ),
    .lfsr_valid_i            ( lfsr_valid     ),
    .cache_rd_ena_i          ( s1_reqv_nobyps ),
    .cache_wr_ena_i          ( control.wr     ),
    .way_valid_bits_i        ( way_valid_bits ),
    .valid_beat_i            ( frsp_mem.valid  &~ frsp_mem.inv.valid ),
    .cmp_en_q                ( s2_reqv_nobyps ),
    .data_way_req_o          ( wr_req_valid   )
);                                                               

data_sram _data_sram_(
    .clk_i          ( clk_i          ),
    .req_i          ( data_req_valid ),
    .we_i           ( control.wr     ),
    .data_i         ( frsp_mem.data  ),
    .addr_i         ( sram_index     ),
    .data_o         ( cline_data_rd  ) 
);
     
tag_sram _tag_sram_(
    .clk_i      ( clk_i          ),  
    .rstn_i     ( rstn_i         ),  
    .req_i      ( tag_req_valid  ),  
    .we_i       ( valid_bit      ),  
    .vbit_i     ( valid_bit      ),  
    .flush_i    ( dreq_i.flush   ),  
    .data_i     ( tag_q          ),  
    .addr_i     ( sram_index      ),  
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
logic s2_dreq_valid;
logic s2_replay;

logic [1:0] next_beatid ;

cline_t  data_rd_mem ;
bypass_t bypass      ;

// because the tlb could response with a xcpt
assign s2_hit_or_xcpt   = hit | tresp_s2.xcpt; 
assign s2_flush_or_kill = s2_flush | s2_kill; 

// Response to core 
assign dresp_o.valid = (hit & (s2_dreq_valid) /*&~ tresp_s2.miss*/) | control.bypass_gnt | (tresp_s2.xcpt & s2_reqv_nobyps);       
assign dresp_o.data  = data_rd_mem ; 

logic aux_test;
assign aux_test = control.ready &~ s2_dreq_valid;

assign dresp_o.vaddr = vaddr_q     ;
assign dresp_o.xcpt  = tresp_s2.xcpt & s2_reqv_nobyps;
assign dresp_o.ready = s2_dreq_valid ? hit | (tresp_s2.xcpt & s2_reqv_nobyps) : control.ready;

icache_checker __checker__(
    .tag_i           ( tag_d          ),    
    .val_bit_i       ( way_valid_bits ),    
    .rd_tag_i        ( way_tags_rd    ),    
    .rd_data_i       ( cline_data_rd  ),    
    .req_valid_i     ( s2_dreq_valid ),
    .bypass_data_i   ( frsp_mem.data  ),
    .bypass_enable_i ( control.bypass_gnt &~ s2_kill), // TODO check if s2_kill is correct here
    .fetch_idx_i     ( vaddr_q[BLOCK_OFFSET-1:BLOCK_OFFSET-2] ),
    .hit_o           ( hit_aux        ),   
    .data_o          ( data_rd_mem    )     
);                                              
assign hit = hit_aux &~ tresp_s2.miss;
assign ctrl_to_s3.valid      = s2_reqv_nobyps & (tresp_s2.miss |~ hit) &~ s2_flush &~ tresp_s2.xcpt ;
assign ctrl_to_s3.tlbmiss    = tresp_s2.miss      ;
assign ctrl_to_s3.xcpt       = tresp_s2.xcpt      ;
assign ctrl_to_s3.dmiss      = ~s2_hit_or_xcpt   ;
assign ctrl_to_s3.flush_kill = s2_flush_or_kill  ;
assign ctrl_to_s3.kill       = s2_kill           ;
assign ctrl_to_s3.flush      = s2_flush          ;

//--------------------------------------------------------------
//                      Stage 3
//--------------------------------------------------------------
logic s3_freq_valid ;
logic fstatus_full;
logic prefetch_became_dmiss;
paddr_t s3_freq_paddr ; 
logic dreq_in_tmp_reg,dreq_infly, dreq_saving_in_tmp; //Señales de comprobación de cada petición
logic   dmiss_stage4_fresp_stage3; // == '1 if the dmiss is in stage3 and the fresp is also in dmiss_stage4_fresp_stage3
logic   dmiss_stage3_fresp_stage3; // == '1 if the dmiss is in stage3 and the fresp is also in stage3

// We can save 1 cycle by malpractising the stages, as its equivalent to do ds3_rs4
assign dmiss_stage4_fresp_stage3 = s4_freq_valid & (s4_freq_paddr == fstatus[fresp_to_pre_q.id].paddr) & fstatus_valid[fresp_to_pre_q.id] & fresp_to_pre_q.valid;
assign dmiss_stage3_fresp_stage3 = s3_freq_valid & (s3_freq_paddr == fstatus[fresp_to_pre_q.id].paddr) & fstatus_valid[fresp_to_pre_q.id] & fresp_to_pre_q.valid;

// first we ask to the prefech module
assign s3_freq_valid = s3_ctrl.valid & s3_ctrl.dmiss &~ s3_ctrl.tlbmiss;

`ifdef PITON_LAGARTO_TILE         
assign s3_freq_paddr = {tag_d,vaddr_q[PAGE_OFFSET-1:BLOCK_OFFSET],{BLOCK_OFFSET{1'b0}}}; // Warning it might drive us to a BUG
`else             
assign s3_freq_paddr = {tag_d,vaddr_q[PAGE_OFFSET-1:BLOCK_OFFSET]};
`endif 


// Filling request to L2
`ifdef PITON_LAGARTO_TILE         
assign s3_freq.valid    = control.freq_gnt | prefetch_valid;//prefetch_req.valid_grant;// registrar ambas señales y mandar al prefetch.sv// CHANGED
`else             
assign s3_freq.valid    = control.freq_gnt | control.pfreq_gnt ;
`endif 

assign s3_freq.paddr    = prefetch_valid &~ s3_freq_valid ? prefetch_req.paddr : s3_freq_paddr ;
assign s3_freq.id       = req_id_sel                                                    ;
assign s3_freq.prefetch = prefetch_valid &~ s3_freq_valid                     ;

reg_ff_d #(logic) dreq_address_fresp(clk_i, rstn_i,
    dreq_address_is_fresp_d,
    dreq_address_is_fresp_q);

assign dreq_address_is_fresp_d = (vaddr_q==fstatus[fresp_i.id].paddr) & 
                                fresp_i.valid &~ fresp_i.inv.valid & fstatus_prefetch[fresp_i.id];           // Cuando implementemos memoria virtual habra que cambiar esto (seguramente por tresp)

logic sel_fstatus_available; //fstatus disponibles en caso de DMISS
logic fstatus_sel_ok;
assign sel_fstatus_available = ~fstatus[req_id_sel].infly;// & s3_freq_valid/*alloc_verify_valid_i en prefetch*/;//TODO hacer que solo se compruebe cuando hay DMISS

icache_ctrl  icache_ctrl (
    .clk_i                   ( clk_i             ),
    .rstn_i                  ( rstn_i            ),
    .ctrl_i                  ( s3_ctrl           ),
    .fstatus_full_i          ( fstatus_full      ), //added
    .req_is_prefetch         ( freq_o.prefetch   ), //TODO cambiar puesto que no esta bien ya que no mantenemos la jerarquia de etapas, estamos usando senal etapa 4 en la etapa 3
    .fresp_valid_i           ( fresp_i.valid &~ fresp_i.inv.valid    ),
`ifdef PITON_LAGARTO_TILE         
    .fill_noc_ack_i          ( fresp_i.noc_ack   ), // Conectar la entrada del noc
`endif 
    .fill_req_ready_i        ( req_isnt_prefetched & req_isnt_infly ),
    .prefetch_req_ready_i    ( prefetch_req.valid                   ),
    .prefetch_hit_i          ( tmp_hit           ),
    .flush_i                 ( /*flush_q*/       ),
    .block_sram_o            ( block_sram        ),
    .req_valid_i             ( /*valid_ireq_q */ ) ,
    .dmiss_stage4_fresp_stage3_i(dmiss_stage4_fresp_stage3),
    .kill_i                  ( /*ireq_kill_q*/       ),
    .kill_d                  ( dreq_i.kill       ),
    .tlb_miss_i              ( /*tresp_s3.miss*/      ),
    .ptw_valid_i             ( tresp_s3.ptw_v     ),
    .xcpt_valid_i            ( tresp_s3.xcpt      ),
    .treq_valid_o            ( /*treq_valid*/        ),
    .fill_beat_valid_i       ( frsp_mem.valid   &~ frsp_mem.inv.valid  ),
    .fill_sent_ack_i         ( fill_req_infly_d  ),
    .prefetch_became_dmiss_i ( prefetch_became_dmiss),
    .unp_req_i               ( dreq_d.valid      ),
    .replay_valid_o          ( replay_valid      ),          
    .lfsr_valid_o            ( lfsr_valid        ),
    .dmiss_stage3_fresp_stage3_i(dmiss_stage3_fresp_stage3),
    .dreq_address_is_fresp_d_i ( dreq_address_is_fresp_d), // TODO delete it as this signal is in stage4 (ctrl is s3!)
    .dreq_address_is_fresp_q_i ( dreq_address_is_fresp_q),
    .dreq_in_tmp_reg_i       ( dreq_in_tmp_reg     ),
    .dreq_infly_i            ( dreq_infly          ),
    .dreq_saving_in_tmp_i    ( dreq_saving_in_tmp  ),
    .freq_i                  ( freq_o              ), // TODO check if giving the freq_o (stage4) to the FSM (stage3) might result in a critical path?
    .fstatus_sel_ok_i        ( fstatus_sel_ok      ),
    .sel_fstatus_available_i ( sel_fstatus_available),
    .dmiss_paddr_is_being_requested_i ( dmiss_paddr_is_being_requested_q),
    .replay_alloc_verify_valid_o ( replay_alloc_verify_valid),
    .control_o               ( control           )    
);                                                               

prefetch __prefetch__ (
    .clk_i ( clk_i ), .rstn_i ( rstn_i )  ,
    .freq_i                 ( freq_o              ) ,
`ifdef PITON_LAGARTO_TILE                              
    .noc_req_ack_i          ( fresp_i.noc_ack     ) ,
    .fill_ack_i             ( control.fill_ack    ) ,
    .req_grant_i            ( control.pfreq_gnt   ) , 
`endif                                                
    .fresp_pref_i           ( fresp_to_pre_q      ) ,
    .prefetch_req_o         ( prefetch_req        ) , 
    .req_id_sel_o           ( req_id_sel          ) ,
    .alloc_verify_valid_i   ( s3_freq_valid  | replay_alloc_verify_valid ) , 
    .alloc_verify_paddr_i   ( s3_freq_paddr       ) ,
    .fresp_valid            ( fresp_valid_pref    ) , // Added as we need to check fresp_i.valid to know when  
    .req_isnt_infly_o       ( req_isnt_infly      ) ,
    .fill_mem_done_i        ( frsp_mem.valid &~ frsp_mem.inv.valid     ) ,
    .fill_mem_id_i          ( frsp_mem.id         ) ,
    .bad_prediction_i       ( bad_prediction      ) ,
    .pfreq_is_in_tmp_i      ( pfreq_is_in_tmp     ) ,
    .req_isnt_prefetched_i  ( req_isnt_prefetched ) ,

    .prefet_sel_o           ( prefet_sel          ) ,
    .tmp_full_i             ( tmp_full            ) ,
    .prefetch_infly_o       ( prefetch_infly      ) ,
    .address_infly_o        ( address_infly       ) ,
    .fstatus_o              ( fstatus             ) ,
    .fstatus_valid_o        ( fstatus_valid       ) ,//Added fstatus_valid_output
    .fstatus_free_o         ( fstatus_full        ) , 
    .fstatus_prefetch_o     ( fstatus_prefetch    ) ,
    .freq_gnt_to_prefetch_i ( freq_gnt_to_prefetch) ,
    .prefetch_became_dmiss_o( prefetch_became_dmiss),
    .dreq_in_tmp_reg_o      ( dreq_in_tmp_reg     ),
    .dreq_infly_o           ( dreq_infly          ),
    .fstatus_sel_ok_o       ( fstatus_sel_ok      ),
    .pfreq_gnt_to_prefetch_i( pfreq_gnt_to_prefetch)
);

tmp_reg __tmp_reg__ (
    .clk_i ( clk_i ), .rstn_i ( rstn_i )  ,
    .fresp_pref_i               ( fresp_to_pre_q    ), // block prefetched 
    .alloc_verify_valid_i       ( s3_freq_valid), // verify if the request has been prefetched
    .alloc_verify_paddr_i       ( s3_freq_paddr),
    .prefetch_infly_i           ( prefetch_infly),
    .address_infly_i            ( address_infly),
    .prefetch_req_i             ( prefetch_req),
    .prefet_sel_i               ( prefet_sel),
    .fstatus_valid_i            ( fstatus_valid),
    .fstatus_i                  ( fstatus),
    .flush_i                    ( s3_flush),

    .tmp_full_o                 ( tmp_full),
    .req_isnt_prefetched_o      ( req_isnt_prefetched),
    .bad_prediction_o           ( bad_prediction),
    .pfreq_is_in_tmp_o          ( pfreq_is_in_tmp),
    .dreq_saving_in_tmp_o       ( dreq_saving_in_tmp),
    .prefetch_mblock_rsp_o      ( prefetch_mblock_rsp)

);

assign prefetch_valid = control.pfreq_gnt & prefetch_req.valid;
assign tmp_hit = prefetch_mblock_rsp.valid;
assign frsp_mem = prefetch_mblock_rsp.valid ? prefetch_mblock_rsp : frsp_q ;

assign dmiss_paddr_is_being_requested_d = (s3_freq_paddr == freq_o.paddr) & s3_freq_valid & freq_o.valid & freq_o.prefetch ;// The use of different-satege signals might result in critical paths
reg_ff_sr #(logic) dmiss_paddr_is_being_requested(clk_i,rstn_i,
                dmiss_paddr_is_being_requested_d,
                frespi_noc_ack_q,
                dmiss_paddr_is_being_requested_d,dmiss_paddr_is_being_requested_q);

reg_ff_d #(logic) ff_fill_noc_ack_i (clk_i, rstn_i, fresp_i.noc_ack, frespi_noc_ack_q);
//--------------------------------------------------------------
//                      Stage 4
//--------------------------------------------------------------
// Input from L2 selection
logic aux1 = ~fstatus_prefetch[fresp_i.id] |  dreq_address_is_fresp_d;
logic aux2 =  fstatus_prefetch[fresp_i.id] &~ dreq_address_is_fresp_d; //Exactamente la negada del selector de fresp_to_mem_d
assign fresp_to_mem_d = (dmiss_stage4_fresp_stage3) ? fresp_to_pre_q : ~fstatus_prefetch[fresp_i.id] ? fresp_i : '0 ; //If dmiss is in stage4 and fresp have been responsed, need to activate the bypass to get it
// assign fresp_to_mem_d.inv       = (dmiss_stage4_fresp_stage3) ? fresp_to_pre_q : ~fstatus_prefetch[fresp_i.id] &~ fresp_i.inv.valid ? fresp_i.inv : '0 ;
// assign fresp_to_mem_d.data      = (dmiss_stage4_fresp_stage3) ? fresp_to_pre_q : ~fstatus_prefetch[fresp_i.id] &~ fresp_i.inv.valid ? fresp_i.data : '0 ;
// assign fresp_to_mem_d.beat      = (dmiss_stage4_fresp_stage3) ? fresp_to_pre_q : ~fstatus_prefetch[fresp_i.id] &~ fresp_i.inv.valid ? fresp_i.beat : '0 ;
// assign fresp_to_mem_d.id        = (dmiss_stage4_fresp_stage3) ? fresp_to_pre_q : ~fstatus_prefetch[fresp_i.id] &~ fresp_i.inv.valid ? fresp_i.id : '0 ;
// assign fresp_to_mem_d.noc_ack   = (dmiss_stage4_fresp_stage3) ? fresp_to_pre_q : ~fstatus_prefetch[fresp_i.id] &~ fresp_i.inv.valid ? fresp_i.noc_ack : '0 ;
// assign fresp_to_mem_d.valid     = (dmiss_stage4_fresp_stage3) ? fresp_to_pre_q : ~fstatus_prefetch[fresp_i.id] &~ fresp_i.inv.valid ? fresp_i.valid &~ fresp_i.inv.valid : '0 ; // TODO Will need to change the invalidation treatments when implementing it 

// assign fresp_to_pre_d =  fstatus_prefetch[fresp_i.id] ? fresp_i : '0 ;
assign fresp_to_pre_d.inv       = fstatus_prefetch[fresp_i.id] &~ fresp_i.inv.valid ? fresp_i.inv : '0 ;
assign fresp_to_pre_d.data      = fstatus_prefetch[fresp_i.id] &~ fresp_i.inv.valid ? fresp_i.data : '0 ;
assign fresp_to_pre_d.beat      = fstatus_prefetch[fresp_i.id] &~ fresp_i.inv.valid ? fresp_i.beat : '0 ;
assign fresp_to_pre_d.id        = fstatus_prefetch[fresp_i.id] &~ fresp_i.inv.valid ? fresp_i.id : '0 ;
assign fresp_to_pre_d.noc_ack   = fstatus_prefetch[fresp_i.id] &~ fresp_i.inv.valid ? fresp_i.noc_ack : '0 ;
assign fresp_to_pre_d.valid     = fstatus_prefetch[fresp_i.id] &~ fresp_i.inv.valid ? fresp_i.valid &~ fresp_i.inv.valid : '0 ;


//--------------------------------------------------------------
//                      Internal Registers
//--------------------------------------------------------------
// reg_ff_sr #(data_type_t) name (clock,rstn,set,clear,d,q);

assign tag_d  = (s2_reqv_nobyps &~ tresp_s2.miss) ? tresp_s2.ppn : tag_q ;  

reg_ff_d  #(tag_t)   ff_reg_tag  (clk_i, rstn_i, tag_d , tag_q );
reg_ff_sr #(vaddr_t) vaddr_reg (clk_i,rstn_i,dreq_i.valid,dreq_i.flush,dreq_i.vaddr,vaddr_q);
reg_ff_sr #(dreq_t)  dreq_reg  (clk_i,rstn_i,bypass.unp_req,replay_from_s3,s2_dreq,dreq_q);

//--------------------------------------------------------------
//                      FF Registers
//--------------------------------------------------------------
// reg_ff_d  #(data_type_t) name (clock,rstn,d,q);

//reg_ff_d #(frsp_t) ff_frsp_i (clk_i, rstn_i, frsp_o);
reg_ff_d #(logic)  ff_fresp_valid_pref(clk_i, rstn_i, frsp_mem.valid, fresp_valid_pref);
// stage 1 -> stage 2
reg_ff_d #(dreq_t) ff_dreq (clk_i, rstn_i, dreq_i        , s2_dreq       );
reg_ff_d #(logic)  ff_dreq_valid(clk_i, rstn_i, dreq_i.valid | replay_valid, s2_dreq_valid); 
reg_ff_d #(logic)  ff_reqv (clk_i, rstn_i, s1_reqv_nobyps, s2_reqv_nobyps);
reg_ff_d #(logic)  ff_replay (clk_i, rstn_i, replay_valid, s2_replay     );
reg_ff_d #(logic)  ff_flus (clk_i, rstn_i, dreq_i.flush  , s2_flush      );
reg_ff_d #(logic)  ff_kill (clk_i, rstn_i, dreq_i.kill   , s2_kill       );
reg_ff_d #(trsp_t) ff_trsp_s2 (clk_i, rstn_i, tresp_i       , tresp_s2       );
reg_ff_d #(logic)  ff_fluss3 (clk_i, rstn_i, s2_flush  , s3_flush      );
// stage 2 -> stage 3
reg_ff_d #(ctrls3_t) ff_ctrl3 (clk_i, rstn_i, ctrl_to_s3, s3_ctrl);
reg_ff_d #(trsp_t) ff_trsp_s3 (clk_i, rstn_i, tresp_s2       , tresp_s3       );

// // stage 3 -> stage 4
reg_ff_sr #(freq_t) id_sel (clk_i, rstn_i,
    control.freq_gnt | prefetch_valid,//(prefetch_req.valid_grant  &~ dreq_infly &~ tmp_hit), //set // TODO prefetch_req.valid_grant may not be as useful as control.pfreq_gnt, as its in 1 more than one cycle...
    fresp_i.noc_ack, //clear
    s3_freq ,freq_o);

//reg_ff_d #(freq_t) ff_freq (clk_i, rstn_i, s3_freq     , freq_o        );
reg_ff_d #(paddr_t) alloc_verify_paddr_dmiss (clk_i, rstn_i, s3_freq_paddr, s4_freq_paddr );
reg_ff_d #(logic) alloc_verify_valid_dmiss (clk_i, rstn_i, s3_freq_valid, s4_freq_valid );
reg_ff_d #(logic) control_freq_gnt (clk_i, rstn_i,  control.freq_gnt,  freq_gnt_to_prefetch ); // Maybe d register would be enough
reg_ff_d #(logic) control_pfreq_gnt (clk_i, rstn_i, control.pfreq_gnt, pfreq_gnt_to_prefetch); // Maybe d register would be enough
// inputs from L2
reg_ff_d #(frsp_t) ff_frsp0 (clk_i, rstn_i, fresp_to_mem_d, frsp_q        );
reg_ff_d #(frsp_t) ff_frsp1 (clk_i, rstn_i, fresp_to_pre_d, fresp_to_pre_q);

endmodule
