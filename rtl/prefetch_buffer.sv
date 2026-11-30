/* -----------------------------------------------------------------------------
 * Copyright (c) 2024-2026 Barcelona Supercomputing Center (BSC)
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
 * File                     : prefetch_buffer.sv
 * Main author & maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
 * -----------------------------------------------------------------------------
 */

//Todo remove the auxiliar signals

module prefetch_buffer
#(
    parameter int unsigned  P_PB_ASSOCIATIVITY      = 2                                             ,
    parameter int unsigned  P_PB_ASSOCIATIVITY_IDX  = $clog2(P_PB_ASSOCIATIVITY)                    ,
    parameter int unsigned  P_WAY_WIDTH             = `ICACHE_PKG_NAME::WAY_WIDTH                ,
    parameter int unsigned  P_N_PB_DBLOCK           = `ICACHE_PKG_NAME::N_PB_DBLOCK              ,
    parameter int unsigned  P_N_PB_DBLOCK_IDX       = $clog2(P_N_PB_DBLOCK)                         ,
    parameter int unsigned  P_WAY_DEPTH             = P_N_PB_DBLOCK/P_PB_ASSOCIATIVITY              ,
    parameter int unsigned  P_PADDR_SIZE            = `ICACHE_PKG_NAME::PADDR_SIZE                   ,
    parameter int unsigned  P_BLOCK_OFFSET          = `ICACHE_PKG_NAME::BLOCK_OFFSET             ,
    parameter int unsigned  P_PB_IDX                = $clog2(P_WAY_DEPTH)                           , // P_PB_IDX is the index needed for the prefetch buffer (As it's depth may vari from the cache DEPTH)
    parameter int unsigned  P_PB_TAG_WIDTH          = P_PADDR_SIZE-(P_BLOCK_OFFSET+P_PB_IDX)        , // Set P_PB_TAG to P_PADDR_SIZE as we want to save and compare ALL the PADDR just to be sure.
    parameter int unsigned  P_FSTATUS_SIZE          = `ICACHE_PKG_NAME::FSTATUS_SIZE             ,
    parameter int unsigned  P_PB_INDEX_END          = P_BLOCK_OFFSET+P_PB_IDX                       ,
    parameter type          p_pb_cline_t            = logic[P_PB_ASSOCIATIVITY-1:0][P_WAY_WIDTH-1:0],
    parameter type          p_paddr_t               = logic[P_PADDR_SIZE-1:0]           ,
    parameter type          p_freq_status_t         = logic                             ,
    parameter type          p_idxfstatus_t          = logic                             ,
    parameter type          p_frsp_t                = logic                             ,
    parameter type          p_pb_idx_t              = logic [P_PB_IDX-1:0]              ,
    parameter type          p_pb_vbitvec_t          = logic [P_PB_ASSOCIATIVITY-1:0]    ,
    parameter type          p_vvec_t                = logic[P_PB_ASSOCIATIVITY-1:0][P_WAY_DEPTH-1:0],
    parameter type          p_pb_tag_t              = logic[P_PB_TAG_WIDTH-1:0]         ,
    parameter type          p_pb_read_tag_t         = logic[P_PB_TAG_WIDTH-1:0][P_PB_ASSOCIATIVITY-1:0],
    parameter type          p_pb_nway_t             = logic [P_PB_ASSOCIATIVITY-1:0]
)
(
    input   logic                               clk_i                       ,  
    input   logic                               rstn_i                      ,
    input   logic                               flush_i                     ,
    input   logic                               kill_i                      ,

    // Writing Interface.
    input   logic[P_FSTATUS_SIZE-1:0]           write_fstatus_valid_i       ,
    input   p_freq_status_t[P_FSTATUS_SIZE-1:0] write_fstatus_i             ,
    input   p_idxfstatus_t                      write_fresp_fstatus_idx_i   ,
    input   p_frsp_t                            write_pref_fresp_i          ,

    // Invalidation interface
    input   logic                               inv_val_i                   ,
    input   p_paddr_t                           inv_paddr_i                 ,

    // Reading Interface
    input   logic                               read_i_valid                ,
    input   p_paddr_t                           read_i_paddr                ,

    output  p_frsp_t                            match_block_o               ,
    output  logic                               match_saving_o              ,
    output  logic                               match_check_done_o          ,
    output  logic                               match_available_n_o         ,
    output  logic                               match_check_in_progress_o   ,
    
    // Control signals
    output  logic                               tmp_full_o                  ,

    input   logic                               dmiss_stage4_fresp_stage3_i
);

p_pb_nway_t way_to_replace;
p_pb_nway_t way_to_access;

logic[P_PB_ASSOCIATIVITY_IDX-1:0] hit_way;
logic   read_valid;
logic   stall_read,s2_stall_read;

logic   read_request_while_writing;
logic   read_request_is_being_written;
p_pb_tag_t  write_tag;
logic   write_pb_block_valid;
p_pb_idx_t idx_to_read, idx_to_write, idx_to_access;
p_pb_cline_t    pb_data_sram_o;
p_pb_vbitvec_t  pb_vbit;
p_pb_tag_t  pb_tag_output[P_PB_ASSOCIATIVITY-1:0];
p_pb_nway_t pb_way_match;
p_paddr_t   write_paddr, read_paddr;
p_paddr_t   s2_read_paddr, stalled_read_paddr;
logic       s2_read_valid;
logic       pb_hit      ;
logic       match_check_done, match_check_test, match_check_done_n;
logic       match_check_in_progress;

//------------------------------
//      Valid bit Vector
//------------------------------
p_vvec_t vbit_vec;

//--------------------------------------------------------------
//                  Invalidation Treatment
//--------------------------------------------------------------

p_paddr_t   inval_paddr, s2_inval_paddr;
logic       inval_valid, s2_inval_valid;
p_pb_nway_t way_to_invalidate_oh; // Way to invalidate in one-hot format
logic       inval_while_read;
logic       kill_while_reading, kill_while_reading_d, kill_while_reading_q; // Signal for kill or flush while reading

assign  inval_valid = inv_val_i;
assign  inval_paddr = inv_paddr_i;

assign  inval_while_read = (inval_valid | s2_inval_valid) & (read_i_valid | s2_stall_read);

assign kill_while_reading   = kill_while_reading_d | kill_while_reading_q;
assign kill_while_reading_d = (read_i_valid | match_check_in_progress) & (kill_i | flush_i);

//--------------------------------------------------------------
//             End of invalidation modifications
//--------------------------------------------------------------

assign  way_to_access   = inval_valid ? '1 :  s2_inval_valid ? way_to_invalidate_oh : ((write_pb_block_valid &~ read_request_is_being_written) ? way_to_replace : '1 );


assign  write_paddr = write_pb_block_valid ? (write_fstatus_i[write_fresp_fstatus_idx_i].paddr) : '0 ;
assign  match_saving_o      = (read_i_paddr == write_paddr) & read_i_valid & write_pb_block_valid; // Not sure if it should check read_i_paddr or read_paddr, as well as read_i_valid or read_valid (mind the differences)
assign  match_check_done    = s2_read_valid;

assign  read_request_while_writing      = read_i_valid & write_pb_block_valid;
assign  read_request_is_being_written   = read_request_while_writing & (read_i_paddr == write_fstatus_i[write_fresp_fstatus_idx_i].paddr);
assign  write_tag   = write_fstatus_i[write_fresp_fstatus_idx_i].paddr[P_PADDR_SIZE-1:P_PB_INDEX_END];

assign  write_pb_block_valid    = (write_pref_fresp_i.valid & write_fstatus_valid_i[write_fresp_fstatus_idx_i]) &~ dmiss_stage4_fresp_stage3_i; // ToDo think relation write_pb_block_valid and read_requests_while_writing further...
assign  idx_to_write    = write_paddr[P_PB_INDEX_END-1:P_BLOCK_OFFSET];
assign  idx_to_read     = read_paddr[P_PB_INDEX_END-1:P_BLOCK_OFFSET];
assign  idx_to_access   = inval_valid ? inval_paddr[P_PB_INDEX_END-1:P_BLOCK_OFFSET] : s2_inval_valid ? s2_inval_paddr[P_PB_INDEX_END-1:P_BLOCK_OFFSET] : (write_pb_block_valid ? idx_to_write : idx_to_read) ;

assign  read_valid  = (read_i_valid | s2_stall_read) &~ stall_read &~ read_request_is_being_written &~ kill_i; //We do not want to save the block if the core already has requested it...
assign  read_paddr  = s2_stall_read ? stalled_read_paddr : read_i_paddr ;
// A read served by the block being written this cycle (read_request_is_being_written: pb_hit,
// the block goes straight to the core and the cache) must not be stalled and replayed: the replay
// misses (the block was not stored here), reports the check as done without a match, and
// Vidriol then sends a demand fill for whatever request is current. Nobody waits for that fill, and
// the next demand miss in DMISS takes its response as its own block: the cache ends up holding a
// neighbouring line under the wrong tag. inval_while_read used to stall such reads.
assign  stall_read  = ((read_request_while_writing &~ read_request_is_being_written) | (write_pb_block_valid & s2_stall_read) | inval_while_read) &~ read_request_is_being_written; //Modified

// Change in case of implementing a different prefetch mechanism or replacement policy
assign  tmp_full_o          = '0;

assign  match_available_n_o     = ~pb_hit;

// genvar needs to be declared in a different way
for(genvar i = 0; i < P_PB_ASSOCIATIVITY; i++) begin: pb_way_match_blk 
    assign  pb_way_match[i] = (s2_read_valid & pb_vbit[i]) ? (pb_tag_output[i] == s2_read_paddr[P_PADDR_SIZE-1:P_PB_INDEX_END]) : '0;
end

assign  pb_hit  = ((|pb_way_match) | read_request_is_being_written) &~ kill_while_reading;

icache_tzc_idx #(
    .P_ASSOCIATIVITY     ( P_PB_ASSOCIATIVITY     )
) tzc_idx (
    .in_i  ( pb_way_match   ),
    .way_o ( hit_way        )
);

assign  match_block_o   = '{
        valid       : pb_hit                    ,    
        data        : (pb_hit ? (read_request_is_being_written ? write_pref_fresp_i.data : pb_data_sram_o[hit_way]) : '0 ),
        id          : '0                        ,
        inv         : read_request_is_being_written ? write_pref_fresp_i.inv : '0,
        noc_ack     : '0                                                                                    
};


// Keep in mind that we might be consuming a lot because of calcualting each cycle what the way to replace is.
icache_pb_replace_unit #(
    .P_ASSOCIATIVITY    (P_PB_ASSOCIATIVITY )
) pb_replace_unit(
    .clk_i              ( clk_i         ),
    .rstn_i             ( rstn_i        ),
    .lfsr_valid_i       ( '1            ),
    .cache_wr_ena_i     ( write_pb_block_valid &~ read_request_is_being_written),
    .way_valid_bits_i   ( pb_vbit       ),
    .data_way_req_o     ( way_to_replace)
);

//ToDo remove following signals
p_pb_tag_t     test;
assign test=s2_inval_paddr[P_PADDR_SIZE-1:P_PB_INDEX_END];

for(genvar i = 0; i < P_PB_ASSOCIATIVITY; i++) begin: pb_inv_blk
    assign  way_to_invalidate_oh[i] = s2_inval_valid & pb_vbit[i] & (pb_tag_output[i] == s2_inval_paddr[P_PADDR_SIZE-1:P_PB_INDEX_END]); //ToDo Check the tag selection
end

// Tag and Data outputs are registered!

for (genvar i = 0; i < P_PB_ASSOCIATIVITY; i++) begin: tag_way
    //------------------------------
    //         TAG Memory
    //------------------------------
    vidriol_sram #(
        .P_SRAM_WIDTH ( P_PB_TAG_WIDTH  ),
        .P_SRAM_DEPTH ( P_WAY_DEPTH     )
    ) tag_way_ (
        .clk_i       ( clk_i            ),
        .req_i       ( way_to_access[i] ),
        .we_i        ( write_pb_block_valid &~ read_request_is_being_written     ),
        .data_i      ( write_tag        ),
        .addr_i      ( idx_to_access    ),
        .data_o      ( pb_tag_output[i] )
    );
    
    // This registers is funtioning like 1p SRAMs...maybe we should change them and take advantage of the registers per se 
    always_ff @(posedge clk_i) begin
        if(!rstn_i || flush_i) begin
            vbit_vec[i] <= '0;
            pb_vbit[i]  <= '0;
        end
        else if(way_to_access[i]) begin
            if (way_to_invalidate_oh[i])begin
                vbit_vec[i][idx_to_access] <= 1'b0;
            end
            else if(write_pb_block_valid &~ read_request_is_being_written) vbit_vec[i][idx_to_access] <= 1'b1;
            else pb_vbit[i] <= vbit_vec[i][idx_to_access];
        end
    end
end //tag_way

// ToDo change sram to output the proper size of pb_cline
data_sram #(
    .P_ASSOCIATIVITY    (P_PB_ASSOCIATIVITY ),
    .P_WAY_WIDTH        (P_WAY_WIDTH        ),
    .P_WAY_DEPTH        (P_WAY_DEPTH        )
) pb_data_sram(
    .clk_i  ( clk_i                     ),
    .req_i  ( way_to_access            ),
    .we_i   ( write_pb_block_valid &~ read_request_is_being_written     ),
    .data_i ( write_pref_fresp_i.data   ),
    .addr_i ( idx_to_access             ),
    .data_o ( pb_data_sram_o            )
);

reg_ff_d #(p_paddr_t )   read_paddr_reg   (.clk(clk_i), .rstn(rstn_i), .d(read_i_paddr ), .q(s2_read_paddr  ));
reg_ff_d #(logic     )   read_valid_reg   (.clk(clk_i), .rstn(rstn_i), .d(read_valid   ), .q(s2_read_valid  ));
// A kill or flush drops a stalled read: replayed after the kill, its "check done, no match" made
// Vidriol send a demand fill for the request that followed the kill, racing with that request's own
// check (an orphan fill whose response a later demand miss then took as its block).
reg_ff_d #(logic     )   stall_read_reg   (.clk(clk_i), .rstn(rstn_i), .d(stall_read &~ kill_i &~ flush_i), .q(s2_stall_read  ));
reg_ff_d #(logic     )   inval_valid_reg  (.clk(clk_i), .rstn(rstn_i), .d(inval_valid  ), .q(s2_inval_valid ));
reg_ff_d #(p_paddr_t )   inval_paddr_reg  (.clk(clk_i), .rstn(rstn_i), .d(inval_paddr  ), .q(s2_inval_paddr ));

reg_ff_sr #(logic           ) kill_while_read_reg  (.clk(clk_i),.rstn(rstn_i),.s(kill_while_reading_d), .r(~kill_i), .d(kill_while_reading_d ), .q(kill_while_reading_q ));
reg_ff_sr #(p_paddr_t       ) stall_read_paddr_reg (.clk(clk_i),.rstn(rstn_i),.s(stall_read), .r('0), .d(read_paddr), .q(stalled_read_paddr));

assign  match_check_in_progress_o = (read_i_valid | match_check_in_progress);
assign  match_check_done_o  = s2_read_valid | kill_while_reading;

reg_ff_sr #(logic           ) check_done_reg                (.clk(clk_i),.rstn(rstn_i),.s(match_check_done), .r(read_i_valid), .d(match_check_done), .q(match_check_done_n));
// A read starting in the cycle the previous check completes keeps the check in progress (the reset
// used to win, Vidriol became ready and the new read's late result went to the next request).
reg_ff_sr #(logic           ) match_check_in_progress_reg   (.clk(clk_i),.rstn(rstn_i),.s(read_i_valid &~ read_request_is_being_written),.r(kill_while_reading | (match_check_done &~ (read_i_valid &~ read_request_is_being_written))), .d('1), .q(match_check_in_progress));

logic   aux_write_while_s2inval;
assign  aux_write_while_s2inval = write_pb_block_valid & s2_inval_valid;

endmodule
