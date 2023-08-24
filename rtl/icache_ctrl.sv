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

import drac_icache_pkg::*;

module icache_ctrl (
    input  logic    clk_i              ,
    input  logic    rstn_i             ,
    input  ctrls3_t ctrl_i             ,
`ifdef PITON_LAGARTO_TILE         
    input  logic fill_req_ack_i        , // the request has been sent
    output logic ctrl_noc_ack_o        ,   
`endif // PITON_LAGARTO_TILE         
    input  logic fill_req_ready_i      , // a dmiss req is ready to be proccess.
    input  logic prefetch_req_ready_i  , // a prefecth request is ready to be proccess.
    input  logic flush_i               ,
    input  logic unp_req_i             , //- A hit on any read cache line.
    //output logic cmp_enable_o       ,
    output logic block_sram_o       , //- Disable read access by fill proccess
    output logic cache_wr_ena_o     , //- Read enable
    output logic replay_valid_o     ,
    output logic lfsr_valid_o       ,
    // from core                         
    input  logic req_valid_i        , //- A valid request. 
    input  logic kill_i             , //- Kill the current request. 
    input  logic kill_d             , //- Kill in the first stage. 
    output logic ready_o            , //- iCache is ready.  
    //output logic resp_valid_o       , //- A valid response.  
    // iTLB interface                        
    input  logic xcpt_valid_i       , //- Some exception occurred.
    input  logic tlb_miss_i         , //- A tlb miss occurred.
    input  logic ptw_valid_i        , //- tlb_miss was solved.
    output logic treq_valid_o       , //. A valid translation request.
    // L2 interface                  
    input  logic fill_done_i        , // The memory requested has been delivered
    input  logic fill_beat_valid_i  , // a chunck is delivered 
    input  logic fill_sent_ack_i    , // a FILL request has been sent.
    output logic fill_req_grant_o     , // dmiss request has been granted.
    output logic prefetch_req_grant_o , // prefetch request has been granted.
    //output logic fill_req_valid_o   , // FILL request is valid.   
    // PMU interface                                           
    output logic miss_o             ,  
    output logic miss_kill_o           
);                                          

//logic new_request       ;
logic hit_i_or_excpt    ;
logic is_flush_or_kill  ;

//- A valid request from the core.
//- There doesn't have to be an IFILL response from the upper level and
//  there have to be a valid request from the core. //TODO:
//assign new_request =  ~fill_beat_valid_i & req_valid_i ;

//assign hit_i_or_excpt   = hit_i   | xcpt_valid_i ;
assign is_flush_or_kill = flush_i | kill_i       ;


//------------------------------------------------------
//   ICACHE MAIN FSM
//------------------------------------------------------

ictrl_state_t state_d, state_q;

always_ff @(posedge clk_i or negedge rstn_i) begin
    if(!rstn_i) state_q <= IDLE;
    else        state_q <= state_d;
end

always_comb begin
    fill_req_grant_o     = 1'b0  ; 
    prefetch_req_grant_o = 1'b0  ; 
    state_d              = IDLE  ;
    ready_o              = 1'b0  ;
    block_sram_o         = 1'b0  ;
    cache_wr_ena_o       = 1'b0  ;
    miss_o               = 1'b0  ;
    miss_kill_o          = 1'b0  ;//PMU
    treq_valid_o         = 1'b0  ;
    replay_valid_o       = 1'b0  ;
    lfsr_valid_o         = 1'b0  ;
`ifdef PITON_LAGARTO_TILE         
    ctrl_noc_ack_o       = 1'b0  ;  
`endif // PITON_LAGARTO_TILE         
    case (state_q)
        /*IDLE: begin //000 -idle
            //state_d =  ( is_flush_or_kill || !new_request )                ? IDLE     : 
            //           ( !hit_i_or_excpt && !tlb_miss_i && new_request )   ? MISS     : 
            //           ( hit_i_or_excpt  && !tlb_miss_i && new_request)    ? IDLE     : 
            //                                                                 TLB_MISS ; 
            //
            state_d           =  (ctrl_i.tlbmiss & ctrl_i.valid) ? TLB_MISS : (ctrl_i.dmiss & ctrl_i.valid) ? MISS : IDLE ; 
            treq_valid_o      = 1'b0;
            cmp_enable_o      = 1'b1;
            block_sram_o    = 1'b0;
            ready_o           = (hit_i_or_excpt || !new_request) && !flush_i;
            fill_req_valid_o  = ( !hit_i_or_excpt  && !tlb_miss_i   && 
                                  !is_flush_or_kill &&  new_request && !kill_d);
            miss_o            = 1'b0  ;//PMU
            miss_kill_o       = 1'b0  ;//PMU
            resp_valid_o      = ( hit_i_or_excpt && !tlb_miss_i && 
                                 !is_flush_or_kill && new_request) ;
            cache_wr_ena_o    = 1'b0  ;
            replay_valid_o    = 1'b0;
        end*/
        IDLE: begin //000 - 
            state_d           =  (ctrl_i.tlbmiss & ctrl_i.valid) ? TLB_MISS  : 
                                 (ctrl_i.dmiss   & ctrl_i.valid) ? DMISS_REQ : 
                                                                   IDLE      ; 
            treq_valid_o      = 1'b0;
            block_sram_o      = 1'b0;
            ready_o           = ~ctrl_i.valid & ~unp_req_i ;
            miss_o            = 1'b0;
            miss_kill_o       = 1'b0;
            cache_wr_ena_o    = 1'b0;
            replay_valid_o    = unp_req_i ;
            lfsr_valid_o      = 1'b0;
            fill_req_grant_o  = fill_req_ready_i & ctrl_i.dmiss & ctrl_i.valid ; 
        end
`ifdef PITON_LAGARTO_TILE         
        DMISS_REQ: begin 
            // waiting for NoC router ack 
            state_d          = fill_req_ack_i ? DMISS : DMISS_REQ    ;
            fill_req_grant_o = ~fill_req_ack_i                       ;
            ctrl_noc_ack_o   = fill_req_ack_i                        ;  
            prefetch_req_grant_o = prefetch_req_ready_i & fill_req_ack_i ; 
        end
`endif // PITON_LAGARTO_TILE         
        DMISS: begin 
            // waiting for a block memory.
            state_d = fill_beat_valid_i ? FILL : ctrl_i.flush_kill ? IDLE : DMISS ;
            cache_wr_ena_o       = fill_beat_valid_i &~ ctrl_i.flush_kill ; 
            ready_o              = fill_beat_valid_i | ctrl_i.flush_kill  ;
            block_sram_o         = fill_beat_valid_i &~ ctrl_i.flush_kill ;
            lfsr_valid_o         = fill_beat_valid_i &~ ctrl_i.flush_kill ;
//`ifdef PITON_LAGARTO_TILE
//            prefetch_req_grant_o = prefetch_req_ready_i &~ fill_req_ack_i ; 
//`else    
            prefetch_req_grant_o = prefetch_req_ready_i                   ; 
//`endif // PITON_LAGARTO_TILE         
        end
        TLB_MISS: begin //010
            state_d = ( is_flush_or_kill && !ptw_valid_i )   ? KILL_TLB   :
                      ( xcpt_valid_i   || is_flush_or_kill ) ? IDLE       :
                      ( ptw_valid_i                      )   ? REPLAY_TLB :
                                                               TLB_MISS   ;             
            treq_valid_o      = 1'b0 ;
            block_sram_o      = 1'b0 ;
            miss_o            = 1'b0 ;
            miss_kill_o       = 1'b0 ;
            ready_o           = 1'b0 ;
            cache_wr_ena_o    = 1'b0 ;
            replay_valid_o    = 1'b0 ;
            lfsr_valid_o      = 1'b0;
        end
        FILL: begin //011 - filling proccess infly
            state_d = (fill_done_i) ? IDLE : FILL ;
            ready_o           = ~unp_req_i ;
            block_sram_o      = ~ctrl_i.flush &~ ctrl_i.xcpt  ;
            cache_wr_ena_o    = fill_beat_valid_i &~ ctrl_i.flush ; 
            miss_o            = 1'b0  ;
            miss_kill_o       = 1'b0  ;
            treq_valid_o      = 1'b0  ;  
            replay_valid_o    = fill_done_i & unp_req_i;
            lfsr_valid_o      = 1'b0;
        end
        //TODO:En caso de flush solo devemos esperar a que se realice el flush,
        //o en caso de un kill, solo esperar a que se invalide el bit de valido.
        //Pero hay un TODO que optimiza este proceso de invalidacion.
        //Se puede estar ignorando las entradas, en todo caso que se tenga que realizar
        //un request a L2 en teoria se podría realizar.
        KILL: begin //100
            //- data will be ignored.
            state_d = (!fill_sent_ack_i) ? IDLE : KILL;
            //cmp_enable_o      = 1'b0  ;
            ready_o           = 1'b0  ; 
            //resp_valid_o      = 1'b0  ;
            block_sram_o    = 1'b0  ;
            cache_wr_ena_o    = 1'b0  ;
            miss_o            = 1'b0  ;
            miss_kill_o       = 1'b1  ;//PMU
            treq_valid_o      = 1'b0  ;
            //fill_req_valid_o  = 1'b0  ;
            replay_valid_o    = 1'b0  ;
            lfsr_valid_o      = 1'b0;
        end
        REPLAY_TLB: begin //101
            state_d           = IDLE   ;
            //cmp_enable_o      = 1'b1 ;
            ready_o           = xcpt_valid_i ;
            //resp_valid_o      = xcpt_valid_i ;
            block_sram_o    = (!is_flush_or_kill && !xcpt_valid_i );
            cache_wr_ena_o    = 1'b0  ;
            miss_o            = 1'b0  ;
            miss_kill_o       = 1'b0 ;//PMU
            treq_valid_o      = (!is_flush_or_kill && !xcpt_valid_i ); 
            //fill_req_valid_o  = 1'b0  ;
            replay_valid_o    = (!is_flush_or_kill && !xcpt_valid_i );
            lfsr_valid_o      = 1'b0;
        end
        KILL_TLB: begin //110
            //- It must wait to translation response
            state_d           = (ptw_valid_i) ? IDLE : KILL_TLB;
            //cmp_enable_o      = 1'b0  ;
            ready_o           = ptw_valid_i;
            //resp_valid_o      = 1'b0  ;
            block_sram_o    = 1'b0  ;
            cache_wr_ena_o    = 1'b0  ;
            miss_o            = 1'b0  ;
            miss_kill_o       = 1'b0  ;//PMU
            treq_valid_o      = 1'b0  ;
            //fill_req_valid_o  = 1'b0  ;
            replay_valid_o    = 1'b0  ;
            lfsr_valid_o      = 1'b0;
        end
    endcase
end


//Monitor
`ifdef ICACHE_MONITOR
always_comb begin 
    //if (hit_i && new_request) 
    //    $display ("HIT!");
    //if (hit_i && !new_request) begin 
    //        $error   ("A strange hit");
    //        $finish;
    //end
    //assert (hit_i && new_request) $display ("A new hit!..");
    //else begin  
    //    $error   ("A strange hit");
    //    $finish;
    //end
end
`endif


endmodule

