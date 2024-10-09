/* -----------------------------------------------
 * Project Name   : DRAC
 * File           : icache_ctrl.sv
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


module icache_ctrl 
    import drac_icache_pkg::*;
(
    input  logic    clk_i                       ,
    input  logic    rstn_i                      ,
    input  ctrls3_t ctrl_i                      ,
    input  logic    fstatus_full_i              ,
    input  logic    req_is_prefetch             ,
<<<<<<< HEAD
    input  logic    fill_noc_ack_i              , // the request has been sent
=======

`ifdef PITON_LAGARTO_TILE         
    input  logic    fill_noc_ack_i              , // the request has been sent
`endif // PITON_LAGARTO_TILE         

>>>>>>> 0fe26d35e740b30030f20e21017b386eb9fc2b92
    input  logic    fill_req_ready_i            , // a dmiss req is ready to be proccess.
    input  logic    prefetch_req_ready_i        , // a prefecth request is ready to be proccess.
    input  logic    prefetch_hit_i              , // a delivery from prefetch registers
    input  logic    flush_i                     ,
    output logic    block_sram_o                , //- Disable read access by fill proccess
    output logic    replay_valid_o              ,
    output logic    lfsr_valid_o                ,

    // Interface with the Core.     
    input  logic    tlb_miss_i                  ,                    
    input  logic    kill_i                      , //- Kill the current request. 

    // Interface with the TLB.                        
    input  logic    xcpt_valid_i                , //- Some exception occurred.
    input  logic    ptw_valid_i                 , //- tlb_miss was solved.
    input  logic    dmiss_stage3_fresp_stage3_i ,
    input  logic    dreq_in_flight_i                ,
    input  logic    dreq_saving_in_tmp_i        ,
    input  freq_t   freq_i                      ,

    // Interface with the L2.                  
    input  logic    fill_beat_valid_i                , // a chunck is delivered 
    input  logic    fill_sent_ack_i             ,
    input  logic    dmiss_paddr_is_being_requested_i ,
    input  logic    invalidation_in_progress_i,
    output logic    replay_alloc_verify_valid_o      ,
    output ctrl_t   control_o           // instruction cache control vector
);                                          

logic is_flush_or_kill;
assign is_flush_or_kill = flush_i | kill_i       ;


//------------------------------------------------------
//   ICACHE MAIN FSM
//------------------------------------------------------

logic fill_noc_ack_q;
logic replay_alloc_verify_valid_q;
logic hold_ptw_if_invalidation, hold_xcp_if_invalidation;

ictrl_state_t state_d, state_q;

always_ff @(posedge clk_i or negedge rstn_i) begin
    if(!rstn_i) state_q <= IDLE;
    else        state_q <= state_d;
end

always_comb begin
    state_d              = IDLE  ;
    block_sram_o         = 1'b0  ;
    replay_valid_o       = 1'b0  ;
    lfsr_valid_o         = 1'b0  ;
    control_o = '0 ;

    case (state_q)
        IDLE: begin //000 - 
            state_d =  ctrl_i.tlbmiss & ctrl_i.valid ? TLB_MISS  : 
<<<<<<< HEAD
=======
`ifdef PITON_LAGARTO_TILE   
>>>>>>> 0fe26d35e740b30030f20e21017b386eb9fc2b92
                    (dreq_in_flight_i) &~ dmiss_stage3_fresp_stage3_i                                           &~ prefetch_hit_i ? DMISS : 
                    (fill_req_ready_i & ctrl_i.dmiss & ctrl_i.valid) &~ dreq_saving_in_tmp_i & fstatus_full_i   &~ prefetch_hit_i? WAIT_FSTATUS :
                    (fill_req_ready_i & ctrl_i.dmiss & ctrl_i.valid) &~ dreq_saving_in_tmp_i & (freq_i.valid & freq_i.prefetch) // These signals should be provided by a hypothetical prefetch FSM in order to avoid critical paths  
                    &~ prefetch_hit_i? WAIT_PREF_REQ:
                    (fill_req_ready_i & ctrl_i.dmiss & ctrl_i.valid) &~ dreq_saving_in_tmp_i &~ fstatus_full_i  &~ prefetch_hit_i? DMISS_REQ : IDLE;

<<<<<<< HEAD
            control_o.ready      = ~ctrl_i.valid &~ replay_alloc_verify_valid_q;
            control_o.freq_gnt   = fill_req_ready_i & ctrl_i.dmiss & ctrl_i.valid &~ fstatus_full_i &~ (freq_i.valid & freq_i.prefetch) &~ prefetch_hit_i &~ dreq_in_flight_i;
=======
`else 
                    fill_req_ready_i & ctrl_i.dmiss & ctrl_i.valid ? DMISS : IDLE ; 
`endif // PITON_LAGARTO_TILE

            control_o.ready      = ~ctrl_i.valid &~ replay_alloc_verify_valid_q;
            control_o.freq_gnt   = fill_req_ready_i & ctrl_i.dmiss & ctrl_i.valid &~ fstatus_full_i &~ (freq_i.valid & freq_i.prefetch) &~ prefetch_hit_i;
>>>>>>> 0fe26d35e740b30030f20e21017b386eb9fc2b92
            control_o.wr         = prefetch_hit_i ; 
            lfsr_valid_o         = prefetch_hit_i ;
            control_o.bypass_gnt = prefetch_hit_i ;
            control_o.pfreq_gnt  = prefetch_req_ready_i &~ control_o.freq_gnt &~ ctrl_i.flush_kill;
            control_o.fill_ack   = fill_noc_ack_i ; // We also need the signal when IDLE for the prefetch ones
        end

<<<<<<< HEAD

=======
`ifdef PITON_LAGARTO_TILE
>>>>>>> 0fe26d35e740b30030f20e21017b386eb9fc2b92
        DMISS_REQ: begin 
            // waiting for NoC router ack 
            state_d = fill_noc_ack_i &~ req_is_prefetch? DMISS : DMISS_REQ ;
            control_o.fill_ack  = fill_noc_ack_i ;
            control_o.pfreq_gnt = prefetch_req_ready_i & fill_noc_ack_i; // TODO check if we should do pfreq_gnt in DMISS_REQ
<<<<<<< HEAD
        end 
=======
        end
`endif // PITON_LAGARTO_TILE    
>>>>>>> 0fe26d35e740b30030f20e21017b386eb9fc2b92

        DMISS: begin 
            // waiting for a block memory.
            state_d = (ctrl_i.flush_kill &~ fill_beat_valid_i) ? KILL : (fill_beat_valid_i) ? IDLE : DMISS;
                        
            control_o.wr         = (fill_beat_valid_i) &~ ctrl_i.flush_kill ;
            block_sram_o         = (fill_beat_valid_i) &~ ctrl_i.flush_kill ;
            lfsr_valid_o         = (fill_beat_valid_i) &~ ctrl_i.flush_kill ;
            control_o.bypass_gnt = (fill_beat_valid_i) &~ ctrl_i.flush_kill ; 
            control_o.pfreq_gnt  = prefetch_req_ready_i;
            
        end

        //TODO: Verify that that in the case of receiving an invalidation and a ptw_valid_i in the same cycle we treat
        //      the invalidation first but we don't lose the replay.
        TLB_MISS: begin //010
            state_d = ( ctrl_i.flush_kill  && !ptw_valid_i )   ? KILL_TLB   : // changed is_flush_or_kill (unconnected) to ctrl_i.flush_kill
                      //( xcpt_valid_i   || ctrl_i.flush_kill)   ? IDLE       :
                      ( ptw_valid_i                        )   ? IDLE       :
                                                               TLB_MISS   ;
            
            replay_valid_o = ~invalidation_in_progress_i & (xcpt_valid_i | ptw_valid_i | hold_ptw_if_invalidation );
        end
        KILL: begin //100
            //- data will be ignored.
            // state_d = (!fill_sent_ack_i) ? IDLE : KILL; // ToDo Change logic
            state_d = fill_beat_valid_i ? IDLE : KILL; // While we dont receive the chunk from L2, we stay in KILL
            control_o.ready = 0; // iCache is not ready as we havent received the invalid chunk yet
            control_o.wr    = 0; // Ignore the data from the chunk
            // ToDo implement fstatus invalidation?
        end
        REPLAY_TLB: begin //101
            state_d           = IDLE   ;
            
            //block_sram_o      = (~ctrl_i.flush_kill & ~xcpt_valid_i ); // No bloqueamos las srams en replay
            // replay_valid_o    = ~ctrl_i.flush_kill;//(~ctrl_i.flush_kill & ~xcpt_valid_i );
            
            control_o.ready   = xcpt_valid_i ;
            block_sram_o      = (!is_flush_or_kill && !xcpt_valid_i );
            replay_valid_o    = (!is_flush_or_kill && !xcpt_valid_i );
            
        end
        KILL_TLB: begin //110
            //- It must wait to translation response
            state_d           = (ptw_valid_i) ? IDLE : KILL_TLB;
            control_o.ready   = '0;
        end
        WAIT_FSTATUS: begin // State to wait until a fstatus is available to do a DMISS_REQ 
            state_d             =  (ctrl_i.flush_kill) ? IDLE : (~fstatus_full_i) ? DMISS_REQ : WAIT_FSTATUS ;
            
            control_o.ready     = '0;
            control_o.freq_gnt  = ~fstatus_full_i ; 
            control_o.pfreq_gnt = '0;
        end
        WAIT_PREF_REQ: begin
            state_d             = (fill_noc_ack_i & dmiss_paddr_is_being_requested_i) ? IDLE : ~fill_noc_ack_q ? WAIT_PREF_REQ : fstatus_full_i ? WAIT_FSTATUS : DMISS_REQ ;

            control_o.freq_gnt = fill_noc_ack_q &~ fstatus_full_i;
            control_o.replay_alloc_verify_valid = fill_noc_ack_i & dmiss_paddr_is_being_requested_i; // TODO check as Im pretty sure we can save up many cycles in that logic
        
        end
    endcase
end

reg_ff_d #(logic) ff_fill_noc_ack_i (clk_i, rstn_i, fill_noc_ack_i, fill_noc_ack_q); // TODO check noc config in order to avoid waste this cycle in the petition
reg_ff_d #(logic) ff_replay_alloc_verify (clk_i, rstn_i, control_o.replay_alloc_verify_valid, replay_alloc_verify_valid_q); // TODO check noc config in order to avoid waste this cycle in the petition

reg_ff_sr #(logic) ff_replay_hold_ptw_if_invalidation (clk_i, rstn_i,
    ptw_valid_i & invalidation_in_progress_i, //set 
    !invalidation_in_progress_i, //clear
    ptw_valid_i, hold_ptw_if_invalidation);


reg_ff_sr #(logic) ff_replay_hold_exception_if_invalidation (clk_i, rstn_i,
    xcpt_valid_i & invalidation_in_progress_i, //set 
    !invalidation_in_progress_i, //clear
    xcpt_valid_i, hold_xcp_if_invalidation);


assign replay_alloc_verify_valid_o = replay_alloc_verify_valid_q;

`ifdef ICACHE_MONITOR
// MONITOR
always_ff @(negedge clk_i) begin
    if (rstn_i) begin
        if (prefetch_hit_i & state_q != IDLE) begin
            $display("%0t Error PREF1: Strange deliver from prefetch registers", $time);
        end
    end
end
`endif


endmodule

