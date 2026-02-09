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
#(
    parameter type  p_req_ctrl_t        = drac_icache_pkg::req_ctrl_t ,
    parameter type  p_freq_t            = logic 
)
(
    input  logic            clk_i                            ,
    input  logic            rstn_i                           ,

    // Control Interface.
    input  logic            kill_i                           ,
    input  p_req_ctrl_t     req_ctrl_i                       ,
    input  logic            dreq_in_flight_i                 ,
    input  logic            dreq_being_requested_i           ,
    input  logic            dreq_prefetch_arrived_i          ,
    input  logic            dreq_fill_sent_n                 ,
    input  logic            dreq_in_tmp_i                    ,
    input  logic            fresp_mem_valid_i                ,
    input  logic            pb_check_done_i                  ,
    input  logic            pb_check_in_progress_i           ,
    input  p_freq_t         freq_sending_i                   ,
    output drac_icache_pkg::ctrl_t control_o                 ,

    // Fstatus Interface.
    input  logic            fstatus_full_i                   ,

    // NoC Interface.
    input  logic            fill_noc_ack_i                   ,

    // Prefetch Interface.
    input  logic            prefetch_req_ready_i             ,


    // Interface with the TLB.                        
    input  logic            xcpt_valid_i                     ,
    input  logic            ptw_valid_i                      ,

    // Miscellaneous.
    input  logic            invalidation_in_progress_i                      ,
    output logic            sram_disable_o                   ,
    output logic            lfsr_valid_o                     ,
    output logic            replay_valid_o                   ,
    output logic            replay_dreq_valid_o
);

logic fill_noc_ack_q;
logic replay_alloc_verify_valid_q;
logic hold_ptw_if_invalidation;
logic expect_send_freq;
logic flush_while_req_d, flush_while_req_q;

logic kill_while_freq_d, kill_while_freq_q;

drac_icache_pkg::ictrl_state_t state_d, state_q;

assign replay_dreq_valid_o = replay_alloc_verify_valid_q;
assign expect_send_freq    = dreq_fill_sent_n & req_ctrl_i.dmiss & req_ctrl_i.valid ;

always_ff @(posedge clk_i or negedge rstn_i) begin
    if(!rstn_i) state_q <= IDLE;
    else        state_q <= state_d;
end

reg_ff_sr #(logic) ff_flush_while_req (
  .clk  ( clk_i             ),
  .rstn ( rstn_i            ),
  .s    ( flush_while_req_d ),
  .r    ( fill_noc_ack_i    ),
  .d    ( flush_while_req_d ),
  .q    ( flush_while_req_q )
);

always_comb begin
    state_d        = state_q  ;
    sram_disable_o = 1'b0  ;
    replay_valid_o = 1'b0  ;
    lfsr_valid_o   = 1'b0  ;
    control_o      = '0 ;
    kill_while_freq_d = '0;
    flush_while_req_d = '0;

    case (state_q)
        // Normal State. This is the default state for normal operation.
        IDLE: begin
            if (req_ctrl_i.tlbmiss & req_ctrl_i.valid) begin
                state_d = TLB_MISS;
            end
            else if ((dreq_in_flight_i &~ dreq_prefetch_arrived_i &~ pb_check_in_progress_i) | (dreq_being_requested_i & fill_noc_ack_i)) begin
                state_d = DMISS;
            end
            else if (expect_send_freq & fstatus_full_i  &~ pb_check_in_progress_i) begin
                state_d = WAIT_FSTATUS;
            end
            else if (expect_send_freq & (freq_sending_i.valid & freq_sending_i.prefetch) &~ pb_check_in_progress_i) begin
                state_d = WAIT_PREF_REQ;
            end
            else if ((expect_send_freq &~ fstatus_full_i &~ pb_check_in_progress_i) | (dreq_being_requested_i &~ fill_noc_ack_i)) begin
                state_d = DMISS_REQ;
            end

            control_o.ready      = (~req_ctrl_i.valid &~ replay_alloc_verify_valid_q &~ pb_check_in_progress_i &~ pb_check_done_i);
            control_o.freq_gnt   = expect_send_freq &~ fstatus_full_i &~ (freq_sending_i.valid & freq_sending_i.prefetch) &~ dreq_in_flight_i &~ pb_check_in_progress_i;
            control_o.wr         = dreq_in_tmp_i;
            lfsr_valid_o         = dreq_in_tmp_i;
            control_o.bypass_gnt = dreq_in_tmp_i;
            control_o.pfreq_gnt  = prefetch_req_ready_i &~ control_o.freq_gnt &~ req_ctrl_i.flush_kill;
            // We also need the signal when IDLE for the prefetches.
            control_o.fill_ack   = fill_noc_ack_i;
        end

        // Waiting for NoC ACK.
        DMISS_REQ: begin 
            control_o.fill_ack  = fill_noc_ack_i;
            control_o.pfreq_gnt = prefetch_req_ready_i & fill_noc_ack_i;
            kill_while_freq_d = req_ctrl_i.kill | kill_while_freq_q |  flush_while_req_d;
            flush_while_req_d = req_ctrl_i.flush_kill | flush_while_req_q;
            
            if (fill_noc_ack_i & (kill_while_freq_d | flush_while_req_d)) begin
                state_d = KILL;
            end
            else if (fill_noc_ack_i & ~freq_sending_i.prefetch) begin
                state_d = DMISS;
            end
            else begin
                state_d = DMISS_REQ;
            end
        end 
        // Wait for the memory block.
        DMISS: begin 
            control_o.wr         = (fresp_mem_valid_i) &~ req_ctrl_i.flush_kill;
            sram_disable_o       = (fresp_mem_valid_i) &~ req_ctrl_i.flush_kill;
            lfsr_valid_o         = (fresp_mem_valid_i) &~ req_ctrl_i.flush_kill;
            control_o.bypass_gnt = (fresp_mem_valid_i) &~ req_ctrl_i.flush_kill; 
            control_o.pfreq_gnt  = prefetch_req_ready_i;

            if (fresp_mem_valid_i)
                state_d = IDLE;
            else if (req_ctrl_i.flush_kill)
                state_d = KILL;
        end
        // Wait for the translation response or a flush_kill.
        TLB_MISS: begin 
            replay_valid_o = (xcpt_valid_i | ptw_valid_i | hold_ptw_if_invalidation) &~ invalidation_in_progress_i &~ kill_i &~ (ptw_valid_i & req_ctrl_i.flush_kill) ;

            if ((ptw_valid_i & kill_i) | (ptw_valid_i & req_ctrl_i.flush_kill) | (xcpt_valid_i | ptw_valid_i | hold_ptw_if_invalidation) &~ invalidation_in_progress_i &~ kill_i)
                state_d = IDLE;
            else if (req_ctrl_i.flush_kill &~ ptw_valid_i)
                state_d = KILL_TLB;
        end
        // While we dont receive the chunk from L2, we stay in KILL.
        KILL: begin 
             // iCache is not ready as we havent received the invalid chunk yet.
            control_o.ready = 0;
            control_o.wr    = 0;

            if (fresp_mem_valid_i)
                state_d = IDLE;
        end
        REPLAY_TLB: begin
            control_o.ready   = xcpt_valid_i;
            sram_disable_o    = (!kill_i && !xcpt_valid_i);
            replay_valid_o    = (!kill_i && !xcpt_valid_i);

            state_d           = IDLE;
        end
        // Wait for the translation response.
        KILL_TLB: begin 
            control_o.ready   = '0;

            if (ptw_valid_i)
                state_d = IDLE;
        end
        // State to wait until a fstatus is available to do a DMISS_REQ.
        WAIT_FSTATUS: begin 
            control_o.ready     = '0;
            control_o.freq_gnt  = ~fstatus_full_i &~ req_ctrl_i.flush_kill; 
            control_o.pfreq_gnt = '0;

            if (req_ctrl_i.flush_kill)
                state_d = IDLE;
            else if (~fstatus_full_i)
                state_d = DMISS_REQ;
        end
        // Wait until the prefetch request is ACKed by the NoC.
        WAIT_PREF_REQ: begin
            control_o.freq_gnt = fill_noc_ack_q &~ fstatus_full_i;
            control_o.replay_alloc_verify_valid = fill_noc_ack_i & dreq_being_requested_i;
            if (req_ctrl_i.flush_kill)
                state_d = IDLE;
            else if (fill_noc_ack_q & dreq_being_requested_i)
                state_d = DMISS;
            else if (fill_noc_ack_q )
                state_d = fstatus_full_i ? WAIT_FSTATUS : DMISS_REQ;
        
        end
        default: begin
            `ifdef ICACHE_MONITOR
            $display("%0t Error CTRL: Wrong case selected", $time);
            `endif
        end
    endcase
end

reg_ff_d  #(logic) ff_fill_noc_ack                    ( clk_i, rstn_i, fill_noc_ack_i,                      fill_noc_ack_q );
reg_ff_d  #(logic) ff_replay_alloc_verify             ( clk_i, rstn_i, control_o.replay_alloc_verify_valid, replay_alloc_verify_valid_q );
reg_ff_sr #(logic) ff_replay_hold_ptw_if_invalidation ( clk_i, rstn_i, ptw_valid_i & invalidation_in_progress_i, !invalidation_in_progress_i, ptw_valid_i, hold_ptw_if_invalidation );
reg_ff_sr #(logic) ff_kill_while_freq (
  .clk(clk_i), .rstn(rstn_i),
  .s(kill_while_freq_d),
  .r(fill_noc_ack_i),
  .d(kill_while_freq_d),
  .q(kill_while_freq_q)
); //ToDo check if this logic is correct on synthesis time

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

