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
    input  logic    clk_i              ,
    input  logic    rstn_i             ,
    input  ctrls3_t ctrl_i             ,
    input  logic    fstatus_full_i     , //added
    input  logic    req_is_prefetch    ,
    input  logic    fresp_valid_i      ,
`ifdef PITON_LAGARTO_TILE         
    input  logic fill_noc_ack_i        , // the request has been sent
`endif // PITON_LAGARTO_TILE         
    input  logic fill_req_ready_i      , // a dmiss req is ready to be proccess.
    input  logic prefetch_req_ready_i  , // a prefecth request is ready to be proccess.
    input  logic prefetch_hit_i        , // a delivery from prefetch registers
    input  logic flush_i               ,
    input  logic unp_req_i             , //- A hit on any read cache line.
    //output logic cmp_enable_o       ,
    output logic block_sram_o       , //- Disable read access by fill proccess
    output logic replay_valid_o     ,
    output logic lfsr_valid_o       ,
    // from core                         
    input  logic req_valid_i        , //- A valid request. 
    input  logic kill_i             , //- Kill the current request. 
    input  logic kill_d             , //- Kill in the first stage. 
    // iTLB interface                        
    input  logic xcpt_valid_i       , //- Some exception occurred.
    input  logic tlb_miss_i         , //- A tlb miss occurred.
    input  logic ptw_valid_i        , //- tlb_miss was solved.
    input  logic prefetch_became_dmiss_i,
    output logic treq_valid_o       , //. A valid translation request.
    // L2 interface                  
    input  logic fill_beat_valid_i  , // a chunck is delivered 
    input  logic fill_sent_ack_i    , // a FILL request has been sent.
    output ctrl_t control_o           // instruction cache control vector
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
    state_d              = IDLE  ;
    block_sram_o         = 1'b0  ;
    replay_valid_o       = 1'b0  ;
    lfsr_valid_o         = 1'b0  ;
    control_o = '0 ; 
    case (state_q)
        IDLE: begin //000 - 
            state_d =  ctrl_i.tlbmiss & ctrl_i.valid ? TLB_MISS  : 
`ifdef PITON_LAGARTO_TILE         
                       fill_req_ready_i & ctrl_i.dmiss & ctrl_i.valid ? DMISS_REQ : 
                       prefetch_became_dmiss_i &~ fresp_valid_i? DMISS : IDLE ;
`else 
                       fill_req_ready_i & ctrl_i.dmiss & ctrl_i.valid ? DMISS : IDLE ; 
`endif // PITON_LAGARTO_TILE         
            control_o.ready    = ~ctrl_i.valid ;
            control_o.freq_gnt = fill_req_ready_i & ctrl_i.dmiss & ctrl_i.valid ; 
            control_o.wr         = prefetch_hit_i ; // Igual tenemos que tocar cosas en el caso en el que recibamos un DMISS del core y el bloque pedido en ese DMISS en un FRESP de L2 en el mismo ciclo
            lfsr_valid_o         = prefetch_hit_i ;
            control_o.bypass_gnt = prefetch_hit_i ;
            control_o.pfreq_gnt  = prefetch_req_ready_i &~ control_o.freq_gnt &~ ctrl_i.flush_kill; 
        end
`ifdef PITON_LAGARTO_TILE         
        DMISS_REQ: begin 
            // waiting for NoC router ack 
            state_d = fill_noc_ack_i &~ req_is_prefetch? DMISS : DMISS_REQ ;
            control_o.fill_ack  = fill_noc_ack_i ;  
            control_o.freq_gnt  = ~fill_noc_ack_i ;
            control_o.pfreq_gnt = prefetch_req_ready_i & fill_noc_ack_i;
        end
`endif // PITON_LAGARTO_TILE         
        DMISS: begin 
            // waiting for a block memory.
            state_d = ctrl_i.flush_kill ? KILL : fill_beat_valid_i ? IDLE : DMISS;
                        
            control_o.wr         = fill_beat_valid_i &~ ctrl_i.flush_kill ;
            block_sram_o         = fill_beat_valid_i &~ ctrl_i.flush_kill ;
            lfsr_valid_o         = fill_beat_valid_i &~ ctrl_i.flush_kill ;
            control_o.pfreq_gnt  = prefetch_req_ready_i;
            control_o.bypass_gnt = fill_beat_valid_i &~ ctrl_i.flush_kill ; 
        end
        TLB_MISS: begin //010
            state_d = ( is_flush_or_kill && !ptw_valid_i )   ? KILL_TLB   :
                      ( xcpt_valid_i   || is_flush_or_kill ) ? IDLE       :
                      ( ptw_valid_i                      )   ? REPLAY_TLB :
                                                               TLB_MISS   ;      
        end
        //TODO:En caso de flush solo devemos esperar a que se realice el flush,
        //o en caso de un kill, solo esperar a que se invalide el bit de valido. (bit de valido del fresp??)
        //Pero hay un TODO que optimiza este proceso de invalidacion.
        //Se puede estar ignorando las entradas, 
        //en todo caso que se tenga que realizar
        //un request a L2 en teoria se podría realizar.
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
            control_o.ready   = xcpt_valid_i ;
            block_sram_o      = (!is_flush_or_kill && !xcpt_valid_i );
            replay_valid_o    = (!is_flush_or_kill && !xcpt_valid_i );
        end
        KILL_TLB: begin //110
            //- It must wait to translation response
            state_d           = (ptw_valid_i) ? IDLE : KILL_TLB;
            control_o.ready   = ptw_valid_i;
        end
    endcase
end


// MONITOR
always_ff @(negedge clk_i) begin
    if (rstn_i) begin
        if( prefetch_hit_i & state_q != IDLE ) begin
            $display("%0t Error PREF1: Strange deliver from prefetch registers",$time);
        end
    end
end


endmodule

