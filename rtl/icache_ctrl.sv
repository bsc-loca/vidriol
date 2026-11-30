/* -----------------------------------------------------------------------------
 * Copyright (c) 2022-2026 Barcelona Supercomputing Center (BSC)
 * SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
 *
 * Licensed under the Solderpad Hardware License v 2.1 (the "License"); you may
 * not use this file except in compliance with the License, or, at your option,
 * the Apache License version 2.0. You may obtain a copy of the License at
 * https://solderpad.org/licenses/SHL-2.1/
 *
 * Unless required by applicable law or agreed to in writing, any work
 * distributed under the License is distributed on an "AS IS" BASIS, WITHOUT
 * WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied. See the
 * License for the specific language governing permissions and limitations
 * under the License.
 * -----------------------------------------------------------------------------
 * Project                  : Vidriol
 * File                     : icache_ctrl.sv
 * Main author & maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
 * Original code            : Neiel Leyva
 * Contributors             : Víctor Jiménez, Guillem Nieto
 * -----------------------------------------------------------------------------
 */

module icache_ctrl 
    import drac_icache_pkg::*, `ICACHE_PKG_NAME::*;
#(
    parameter int unsigned FETCH_SIZE     = 32                         , // Size in Bytes of the bus of fetch deliver to the core
    parameter int unsigned FETCH_WIDTH    = FETCH_SIZE*8               ,
    parameter int unsigned NC_LINE_WIDTH  = 64                          , // Size in Bytes of requested non-cacheable blocks in Bytes
    parameter int unsigned NC_LINE_SIZE   = NC_LINE_WIDTH/8            ,
    parameter int unsigned NUM_NC_REQ     = (FETCH_WIDTH/NC_LINE_WIDTH),
    parameter int unsigned NUM_NC_REQ_IDX = $clog2(NUM_NC_REQ)         ,
    parameter int unsigned PADDR_SIZE     = 40                         ,

    parameter type  p_req_ctrl_t        = drac_icache_pkg::req_ctrl_t  ,
    parameter type  p_freq_t            = `ICACHE_PKG_NAME::freq_t                       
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
    input  logic            s2_kill_signal                   ,
    input  logic            s2_flush_signal                  ,
    input  p_freq_t         freq_sending_i                   ,
    output drac_icache_pkg::ctrl_t control_o                 ,

    // Fstatus Interface.
    input  logic            fstatus_full_i                   ,

    // NoC Interface.
    input  logic            fill_noc_ack_i                   ,

    // Prefetch Interface.
    input  logic            prefetch_req_ready_i             ,

    // NC requests Interface.
    input  logic            nc_req_valid_i                   ,
    input  logic[PADDR_SIZE-1:0] nc_block_req_paddr_i,
    output logic[PADDR_SIZE-1:0] nc_subline_paddr_o,
    output logic            nc_buffer_write_o                ,
    output logic            nc_buffer_read_o                 ,
    output logic            nc_resp_core_valid_o             ,

    // Interface with the TLB.                        
    input  logic            xcpt_valid_i                     ,
    input  logic            ptw_valid_i                      ,

    // Miscellaneous.
    input  logic            invalidation_in_progress_i       ,
    output logic            sram_disable_o                   ,
    `ifdef ICACHE_RAND_REP
    output logic            lfsr_valid_o                     ,
    `endif
    output logic            miss_o                           , // PMU
    output logic            miss_kill_o                      , // PMU
    output logic            replay_valid_o                   ,
    output logic            replay_dreq_valid_o
);

logic new_request;
logic fill_noc_ack_q;
logic replay_alloc_verify_valid_q;
logic hold_ptw_if_invalidation;
logic expect_send_freq;
logic infly_req_is_nc_d, infly_req_is_nc_q;

logic kill_while_freq_d, kill_while_freq_q;
logic flush_while_freq_d, flush_while_freq_q;
logic kill_while_fresp;

logic nc_chunk_delivered;
logic[NUM_NC_REQ_IDX:0] nc_num_req_d, nc_num_req_q;

logic aux_req_numd_condition;

drac_icache_pkg::ictrl_state_t state_d, state_q;

assign new_request         = dreq_fill_sent_n & req_ctrl_i.dmiss & req_ctrl_i.valid &~ fresp_mem_valid_i;
assign replay_dreq_valid_o = replay_alloc_verify_valid_q;
assign expect_send_freq    = dreq_fill_sent_n & req_ctrl_i.dmiss & req_ctrl_i.valid ; // Very similar to new_request...
assign infly_req_is_nc_d   = req_ctrl_i.dmiss & req_ctrl_i.valid & req_ctrl_i.nc_req; // &~ (freq_sending_i.valid & freq_sending_i.prefetch);
assign kill_while_fresp    = fresp_mem_valid_i & (req_ctrl_i.flush_kill | s2_kill_signal);

always_ff @(posedge clk_i or negedge rstn_i) begin
    if(!rstn_i) state_q <= IDLE;
    else        state_q <= state_d;
end

reg_ff_sr #(logic[NUM_NC_REQ_IDX:0]) ff_num_nc_req (
  .clk  ( clk_i             ),
  .rstn ( rstn_i            ),
  .s    ( nc_chunk_delivered),
  .r    ( infly_req_is_nc_d ),
  .d    ( nc_num_req_d      ),
  .q    ( nc_num_req_q      )
);

reg_ff_sr #(logic) ff_req_is_nc (
  .clk  ( clk_i            ),
  .rstn ( rstn_i           ),
  .s    ( req_ctrl_i.dmiss & req_ctrl_i.valid ),
  .r    ( fresp_mem_valid_i | req_ctrl_i.kill),
  .d    ( infly_req_is_nc_d),
  .q    ( infly_req_is_nc_q)
);

always_comb begin
    state_d              = state_q ;
    sram_disable_o       = 1'b0    ;
    replay_valid_o       = 1'b0    ;  
    `ifdef ICACHE_RAND_REP
    lfsr_valid_o   = 1'b0  ;
    `endif
    control_o            = '0      ;
    kill_while_freq_d    = '0      ;
    flush_while_freq_d   = '0      ;
    nc_buffer_read_o     = '0      ;
    nc_buffer_write_o    = '0      ;
    nc_chunk_delivered   = '0      ;
    nc_num_req_d         = '0      ;
    nc_subline_paddr_o   = '0      ;
    nc_resp_core_valid_o = '0      ;
    miss_o               = '0      ;
    miss_kill_o          = '0      ;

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
            else if (expect_send_freq & (freq_sending_i.valid & freq_sending_i.prefetch) &~ pb_check_in_progress_i | (infly_req_is_nc_d & freq_sending_i.valid & freq_sending_i.prefetch)) begin
                state_d = WAIT_PREF_REQ;
            end
            else if (infly_req_is_nc_d) begin
                state_d = NC_MISS;
            end
            else if ((expect_send_freq &~ fstatus_full_i &~ pb_check_in_progress_i) | (dreq_being_requested_i &~ fill_noc_ack_i)) begin
                state_d = DMISS_REQ;
            end

            control_o.ready      = (~req_ctrl_i.valid &~ replay_alloc_verify_valid_q &~ pb_check_in_progress_i &~ pb_check_done_i);
            control_o.freq_gnt   = (expect_send_freq &~ fstatus_full_i &~ (freq_sending_i.valid & freq_sending_i.prefetch) &~ dreq_in_flight_i &~ pb_check_in_progress_i);
            control_o.nc_grant   = '0; // We don't want to send the nc_req from the IDLE state but from the NC_MISS state, for correctness
            control_o.wr         = dreq_in_tmp_i;
            `ifdef ICACHE_RAND_REP
            lfsr_valid_o         = dreq_in_tmp_i;
            `endif
            control_o.bypass_gnt = dreq_in_tmp_i;
            control_o.pfreq_gnt  = prefetch_req_ready_i &~ control_o.freq_gnt &~ req_ctrl_i.flush_kill &~ nc_req_valid_i;
            // We also need the signal when IDLE for the prefetches.
            control_o.fill_ack   = fill_noc_ack_i;
            
        end

        // Waiting for NoC ACK.
        DMISS_REQ: begin 
            state_d = (fill_noc_ack_i & (req_ctrl_i.flush_kill | kill_while_freq_q | flush_while_freq_q)) ? KILL : ((fill_noc_ack_i &~ freq_sending_i.prefetch) ? DMISS : DMISS_REQ);

            miss_o               = '1;
            control_o.fill_ack  = fill_noc_ack_i;
            control_o.pfreq_gnt = prefetch_req_ready_i & fill_noc_ack_i;
            control_o.nc_grant  = infly_req_is_nc_q;
            kill_while_freq_d   = req_ctrl_i.kill | kill_while_freq_q | flush_while_freq_d;
            flush_while_freq_d  = req_ctrl_i.flush_kill | flush_while_freq_q;
        end 
        // Wait for the memory block.
        DMISS: begin 
            miss_o               = '1;
            control_o.wr         = (fresp_mem_valid_i) &~ req_ctrl_i.flush_kill &~ infly_req_is_nc_q &~ s2_kill_signal &~ s2_flush_signal;
            sram_disable_o       = (fresp_mem_valid_i) &~ req_ctrl_i.flush_kill &~ s2_kill_signal &~ s2_flush_signal;
            `ifdef ICACHE_RAND_REP
            lfsr_valid_o         = (fresp_mem_valid_i) &~ req_ctrl_i.flush_kill &~ s2_kill_signal &~ s2_flush_signal;
            `endif
            control_o.bypass_gnt = (fresp_mem_valid_i) &~ req_ctrl_i.flush_kill &~ s2_kill_signal &~ s2_flush_signal; 
            control_o.pfreq_gnt  = prefetch_req_ready_i &~ infly_req_is_nc_q;

            if (fresp_mem_valid_i)
                state_d = IDLE;
            else if (req_ctrl_i.flush_kill | s2_kill_signal | s2_flush_signal)
                state_d = KILL;
        end
        // Wait for the translation response or a flush_kill.
        TLB_MISS: begin 
            replay_valid_o = ((xcpt_valid_i | ptw_valid_i) | hold_ptw_if_invalidation) & ((~invalidation_in_progress_i) & (~req_ctrl_i.flush_kill) & (~s2_kill_signal) & (~s2_flush_signal));

            // A walk that already completed during an invalidation (hold_ptw_if_invalidation) counts as
            // completed for a kill too: otherwise the kill took the FSM to KILL_TLB, which waited for a
            // ptw_valid that never came again (fetch wedged).
            if (((ptw_valid_i | hold_ptw_if_invalidation) & (req_ctrl_i.flush_kill | s2_kill_signal | s2_flush_signal)) | (((xcpt_valid_i | ptw_valid_i) | hold_ptw_if_invalidation) & ((~invalidation_in_progress_i) & (~req_ctrl_i.flush_kill))))
                state_d = IDLE;
            else if (req_ctrl_i.flush_kill | s2_kill_signal | s2_flush_signal)
                state_d = KILL_TLB;
        end
        // While we dont receive the chunk from L2, we stay in KILL.
        KILL: begin 
             // iCache is not ready as we havent received the invalid chunk yet.
            control_o.ready = 0;
            control_o.wr    = 0;
            miss_kill_o     = '1;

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

            if (ptw_valid_i | hold_ptw_if_invalidation)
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
        // A non-cacheable request that arrived while the prefetch was being sent (infly_req_is_nc_q) must not be
        // sent from here as a cacheable line fill: once the prefetch is ACKed it goes to NC_MISS, which sends the
        // NC sub-requests (nc_grant) and returns the data through the NC buffer.
        WAIT_PREF_REQ: begin
            control_o.freq_gnt = fill_noc_ack_q &~ fstatus_full_i &~ s2_kill_signal &~ s2_flush_signal &~ kill_while_freq_q &~ flush_while_freq_q &~ req_ctrl_i.flush_kill &~ infly_req_is_nc_q;
            control_o.replay_alloc_verify_valid = fill_noc_ack_i & dreq_being_requested_i &~ infly_req_is_nc_q;
	          if (req_ctrl_i.flush_kill | s2_kill_signal | s2_flush_signal | kill_while_freq_q | flush_while_freq_q)
		            state_d = IDLE;
            else if (fill_noc_ack_q & infly_req_is_nc_q)
                state_d = NC_MISS;
            else if (fill_noc_ack_q & dreq_being_requested_i)
                state_d = DMISS;
            else if (fill_noc_ack_q)
                state_d = fstatus_full_i ? WAIT_FSTATUS : DMISS_REQ;
        
        end
        NC_MISS: begin // State to handle the NC sub-requests
            state_d = req_ctrl_i.flush_kill ? IDLE : (((nc_num_req_q < NUM_NC_REQ) &~ req_ctrl_i.flush_kill) ? NC_WAIT_ACK : IDLE );

            control_o.freq_gnt   = ((nc_num_req_q <  NUM_NC_REQ) &~ req_ctrl_i.flush_kill);
            control_o.nc_grant   = ((nc_num_req_q <  NUM_NC_REQ) &~ req_ctrl_i.flush_kill);

            nc_buffer_read_o     = ((nc_num_req_q == NUM_NC_REQ) &~ req_ctrl_i.flush_kill);
            nc_resp_core_valid_o = ((nc_num_req_q == NUM_NC_REQ) &~ req_ctrl_i.flush_kill);
            nc_subline_paddr_o   = nc_block_req_paddr_i + (NC_LINE_SIZE*nc_num_req_q);
        end
        NC_WAIT_ACK: begin // Wait until req_ack from the hierarchy in the NC sub-requests
            // In case we don't receive the acknowledgment from the hierarchy, we stay in this state, as the communication protocol with the l1.5 adapter demands to keep the request values up until the confirmation via the acknowledgement.
            //    If there is any kill or flush meanwhile, we have to stay here until the ack, and once it arrives, me should go to the KILL state.
            state_d = fill_noc_ack_i ? ((req_ctrl_i.flush_kill | kill_while_freq_d | flush_while_freq_q)? KILL : NC_REQ) : NC_WAIT_ACK; //Previously was flush_while_freq_d, but using the register output should be a better solution

            kill_while_freq_d = req_ctrl_i.kill | kill_while_freq_q |  flush_while_freq_d;
            flush_while_freq_d = req_ctrl_i.flush_kill | flush_while_freq_q;
            //Todo: take in accound a flush_kill during the wait_ack st
            // We don't need to send the freq or the nc grant as, in case the noc_ack is not received, the logic will take care of the situation.
            control_o.fill_ack   =  fill_noc_ack_i;
        end
        NC_REQ: begin // Wait until the NC sub-request has been completed
            state_d = kill_while_fresp ? IDLE : req_ctrl_i.flush_kill ? KILL : (fresp_mem_valid_i ? NC_MISS : NC_REQ);
            
            nc_chunk_delivered = fresp_mem_valid_i &~ req_ctrl_i.flush_kill;
            nc_buffer_write_o  = fresp_mem_valid_i &~ req_ctrl_i.flush_kill;
            nc_num_req_d       = ((nc_num_req_q < NUM_NC_REQ) & nc_chunk_delivered) ? (nc_num_req_q + 1) : '0 ;
        end
        default: begin
            `ifdef ICACHE_MONITOR
            $display("%0t Error iCache-CTRL: Wrong case selected", $time);
            `endif
        end
    endcase
end
assign aux_req_numd_condition = ((nc_num_req_q < NUM_NC_REQ) & nc_chunk_delivered);

reg_ff_d  #(logic) ff_fill_noc_ack                    ( .clk(clk_i), .rstn(rstn_i), .d(fill_noc_ack_i),                      .q(fill_noc_ack_q) );
reg_ff_d  #(logic) ff_replay_alloc_verify             ( .clk(clk_i), .rstn(rstn_i), .d(control_o.replay_alloc_verify_valid), .q(replay_alloc_verify_valid_q) );
reg_ff_sr #(logic) ff_replay_hold_ptw_if_invalidation ( .clk(clk_i), .rstn(rstn_i), .s(ptw_valid_i & invalidation_in_progress_i), .r(!invalidation_in_progress_i), .d(ptw_valid_i), .q(hold_ptw_if_invalidation) );
reg_ff_sr #(logic) ff_kill_while_freq (
  .clk(clk_i), .rstn(rstn_i),
  .s(kill_while_freq_d),
  .r(fill_noc_ack_i),
  .d(kill_while_freq_d),
  .q(kill_while_freq_q)
); //ToDo check if this logic is correct on synthesis time

reg_ff_sr #(logic) ff_flush_while_freq (
  .clk(clk_i), .rstn(rstn_i),
  .s( flush_while_freq_d  ),
  .r( fill_noc_ack_i     ),
  .d( flush_while_freq_d ),
  .q( flush_while_freq_q )
); //ToDo check if this logic is correct on synthesis time

`ifdef ICACHE_MONITOR
// MONITOR
always_ff @(negedge clk_i) begin
    if (rstn_i) begin
        if (prefetch_hit_i & (state_q != IDLE)) begin
            $display("%0t Error PREF1: Strange deliver from prefetch registers", $time);
        end
    end
end
`endif


endmodule
