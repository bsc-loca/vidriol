/* -----------------------------------------------------------------------------
 * Copyright (c) 2021-2026 Barcelona Supercomputing Center (BSC)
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
 * File                     : vidriol_icache_top.sv
 * Main author & maintainer : Joaquín Borràs-Sarsa <joaquim.borras@bsc.es>
 * Original code            : Neiel Leyva
 * Contributors             : Víctor Jiménez, Guillem López-Paradís, Nara Díaz, Guillem Nieto
 * -----------------------------------------------------------------------------
 */

module vidriol_icache_top
#(

    //----------------------------------------------------------------------
    //                        DEFAULT CONFIGURATION
    //    To modify these values use the instance_icache_pkg.sv provided.
    //    In case multiple instances are needed, copy the pkg.sv and change 
    //      it's name, also replacing it on the instantier module.
    //----------------------------------------------------------------------
    
    parameter int unsigned  CACHE_SIZE_KB  = 16 ,  
    // Cache associativity
    parameter int unsigned  ASSOCIATIVITY  = 4  ,  
    // Fetch stage request size in bytes -- 32 Bytes for LOX and 16 Bytes for Sargantana
    parameter int unsigned  FETCH_REQ_SIZE = 32 ,  

    //-----------------------------------------
    //      PARAMETERS
    //---------------------------------------   
    parameter int unsigned  BLOCK_SIZE = `ICACHE_PKG_NAME::BLOCK_SIZE , //
    parameter int unsigned  XLEN       = `ICACHE_PKG_NAME::XLEN,
    parameter int unsigned  PADDR_SIZE = `ICACHE_PKG_NAME::PADDR_SIZE , //
    parameter int unsigned  TAG_OFF    = `ICACHE_PKG_NAME::TAG_OFF    , //
    parameter int unsigned  PFETCH_OFF = `ICACHE_PKG_NAME::PFETCH_OFF ,

    parameter int unsigned  CSR_PREFETCHER_BITS = `ICACHE_PKG_NAME::CSR_PREFETCHER_BITS,

    // data sram configurati    
    parameter int unsigned  WAY_SIZE   = (CACHE_SIZE_KB*1024)/ASSOCIATIVITY , //
    parameter int unsigned  WAY_WIDTH  = BLOCK_SIZE*8                       , // Line size
    parameter int unsigned  WAY_DEPTH  = WAY_SIZE/BLOCK_SIZE                , // cache depth
    parameter int unsigned  TAG_WIDTH  = `ICACHE_PKG_NAME::TAG_WIDTH     , // ToDo review if TAG_WIDTH should be placed in instance_icache_pkg 
    parameter int unsigned  TAG_DEPTH  = WAY_DEPTH                          ,   
    // general configuration    
    parameter int unsigned  FETCH_WIDTH     = FETCH_REQ_SIZE*8          , //
    parameter int unsigned  NUM_FETCHES     = BLOCK_SIZE/FETCH_REQ_SIZE ,
    parameter int unsigned  NUM_FETCHES_IDX = $clog2(NUM_FETCHES)       ,
    parameter int unsigned  NC_LINE_WIDTH   = 64                        , // Size in bits  of the delivered NC lines
    parameter int unsigned  NC_LINE_SIZE    = NC_LINE_WIDTH/8           , // Size in Bytes of the delivered NC lines


    // prefetch configuration
    parameter int unsigned  FSTATUS_SIZE  = `ICACHE_PKG_NAME::FSTATUS_SIZE  , // request to L2 in-fly supported
    parameter int unsigned  DEGREE        = `ICACHE_PKG_NAME::DEGREE        ,
    parameter int unsigned  DEGREE_IDX    = $clog2(DEGREE)                  ,
    parameter int unsigned  NCHUNKS       = `ICACHE_PKG_NAME::NCHUNKS       , // data block splitted
    parameter int unsigned  NCHUNKS_WIDTH = `ICACHE_PKG_NAME::NCHUNKS_WIDTH ,

    // prefetch buffer configuration
    parameter int unsigned  PB_ASSOCIATIVITY   = 2,
    parameter int unsigned  N_PB_DBLOCK        = 64  , // num of mem blocks saved by prefech

    // Sv39 configuratio    
    parameter int unsigned  ITLB_CYCLE  = 0                            ,  //! Pick cycle to do asynch ITLB transaction {0, 1}
    parameter int unsigned  PAGE_OFFSET = `ICACHE_PKG_NAME::PAGE_OFFSET , //
    parameter int unsigned  VPN_WIDTH   = `ICACHE_PKG_NAME::VPN_WIDTH   , //
    parameter int unsigned  VADDR_SIZE  = `ICACHE_PKG_NAME::VADDR_SIZE  , //
    parameter int unsigned  PPN_WIDTH   = `ICACHE_PKG_NAME::PPN_WIDTH   , //

    // cache index
    parameter int unsigned  ASSOCIATIVITY_IDX = $clog2( ASSOCIATIVITY   ) , // 
    parameter int unsigned  FSTATUS_SIZE_IDX  = $clog2( FSTATUS_SIZE    ) , // 
    parameter int unsigned  TAG_IDX_WIDTH     = $clog2( TAG_DEPTH       ) , //  
    parameter int unsigned  TAG_INDEX         = $clog2( WAY_DEPTH       ) , //  
    parameter int unsigned  NCHUNKS_IDX       = $clog2( NCHUNKS         ) , //  
    parameter int unsigned  BLOCK_OFFSET      = $clog2( BLOCK_SIZE      ) , //
    parameter int unsigned  INDEX_WIDTH       = $clog2( WAY_DEPTH       ) , // 
    parameter int unsigned  N_PB_DBLOCK_IDX   = $clog2( N_PB_DBLOCK     ) ,
    parameter int unsigned  INDEX_END         = INDEX_WIDTH + BLOCK_OFFSET,
    parameter int unsigned  XPN_WIDTH   = XLEN - (INDEX_WIDTH + BLOCK_OFFSET),

    parameter type          xaddr_t         = `ICACHE_PKG_NAME::xaddr_t,//logic [XLEN-1:0],
    parameter type          paddr_t         = logic [PADDR_SIZE-1:0],
    parameter type          vaddr_t         = logic [VADDR_SIZE-1:0],
    parameter type          idx_t           = logic [INDEX_WIDTH-1:0],
    parameter type          vpn_t           = logic [VPN_WIDTH-1:0],
    parameter type          ppn_t           = logic [PPN_WIDTH-1:0],
    parameter type          tag_t           = logic [TAG_WIDTH-1:0],
    parameter type          tagidx_t        = logic [TAG_IDX_WIDTH-1:0],
    parameter type          wayidx_t        = logic [ASSOCIATIVITY_IDX-1:0],
    parameter type          nway_t          = logic [ASSOCIATIVITY-1:0],
    parameter type          cline_t         = logic [WAY_WIDTH-1:0],
    parameter type          nfstatus_t      = logic [FSTATUS_SIZE-1:0],
    parameter type          idxfstatus_t    = logic [FSTATUS_SIZE_IDX-1:0],
    parameter type          nchunk_t        = logic [NCHUNKS-1:0],
    parameter type          ndblock_t       = logic [N_PB_DBLOCK-1:0],
    parameter type          idxdblock_t     = logic [N_PB_DBLOCK_IDX-1:0],
    parameter type          cnt_chunk_t     = logic [NCHUNKS_IDX-1:0],
    parameter type          vvec_t          = logic [TAG_DEPTH-1:0],
    parameter type          fetch_t         = logic [FETCH_WIDTH-1:0],
    parameter type          degree_t        = logic [DEGREE_IDX-1:0],
    parameter type          csr_degree_t    = logic [CSR_PREFETCHER_BITS-1:0],

// read ports
    parameter type          rdtagport_t     = logic [ASSOCIATIVITY-1:0][TAG_WIDTH-1:0],
    parameter type          rdclineport_t   = logic [ASSOCIATIVITY-1:0][WAY_WIDTH-1:0],
// tmp register used by the prefetch to save prefeched mem blocks
    parameter type          datablock_t     = logic [N_PB_DBLOCK-1:0][WAY_WIDTH-1:0],

    parameter type          inv_t           = `ICACHE_PKG_NAME::inv_t        ,
    parameter type          dreq_t          = `ICACHE_PKG_NAME::dreq_t       ,
    parameter type          drsp_t          = `ICACHE_PKG_NAME::drsp_t       ,
    parameter type          treq_t          = `ICACHE_PKG_NAME::treq_t       ,
    parameter type          trsp_t          = `ICACHE_PKG_NAME::trsp_t       ,
    parameter type          freq_t          = `ICACHE_PKG_NAME::freq_t       ,
    parameter type          frsp_t          = `ICACHE_PKG_NAME::frsp_t       ,
    parameter type          preq_t          = `ICACHE_PKG_NAME::preq_t       ,
    parameter type          freq_status_t   = `ICACHE_PKG_NAME::freq_status_t
)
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
    input  frsp_t  fresp_i             ,
    output freq_t  freq_o              ,
    //PMU output (so far only for sargantana)
    output logic   imiss_time_pmu_o    ,
    output logic   imiss_kill_pmu_o    ,
    // CSR prefetch control interface
    input  csr_degree_t csr_degree_i   
);

//--------------------------------------------------------------
//               Elaboration-time configuration checks
//--------------------------------------------------------------
// With ways larger than a page, the index bits above PAGE_OFFSET belong to the
// PPN and are only known once the address translation is done.
generate
  if (WAY_SIZE > (1 << PAGE_OFFSET)) begin: way_bigger_than_page
    if (ITLB_CYCLE == 0) begin: itlb_cycle_0
      $warning("Vidriol configuration: WAY_SIZE (%0d B) exceeds the page size (%0d B). The index bits above PAGE_OFFSET must be taken from the translated PPN to avoid aliasing, which places the ITLB lookup on the SRAM addressing path: timing may be worse than expected.",
               WAY_SIZE, (1 << PAGE_OFFSET));
    end
    else begin: itlb_cycle_not_0
      $error("Vidriol configuration: WAY_SIZE (%0d B) exceeds the page size (%0d B) with ITLB_CYCLE=%0d. The translation is not available when the SRAMs are indexed, so this configuration will have aliasing. Please increase the number of ways (ASSOCIATIVITY) or set ITLB_CYCLE to 0.",
             WAY_SIZE, (1 << PAGE_OFFSET), ITLB_CYCLE);
    end
  end
endgenerate

`ifdef ICACHE_ILA
(* dont_touch="true", mark_debug="true" *) dreq_t dbg_dreq_i;
(* dont_touch="true", mark_debug="true" *) drsp_t dbg_drsp_o;
(* dont_touch="true", mark_debug="true" *) frsp_t dbg_fresp_i;
(* dont_touch="true", mark_debug="true" *) freq_t dbg_freq_o;
(* dont_touch="true", mark_debug="true" *) logic  dbg_req_s1;
(* dont_touch="true", mark_debug="true" *) logic  dbg_req_s2;
(* dont_touch="true", mark_debug="true" *) logic  dbg_req_s3;
(* dont_touch="true", mark_debug="true" *) logic  dbg_req_s4;
(* dont_touch="true", mark_debug="true" *) logic  dbg_req_s5;

always @(posedge clk_i) begin: debug_ILA_blk
  // assign dbg_dreq_i  = dreq_i;
  // assign dbg_drsp_o  = drsp_o;
  // assign dbg_fresp_i = fresp_i;
  // assign dbg_freq_o  = freq_o;
  assign dbg_req_s1  = s1_new_request;
  assign dbg_req_s2  = s2_fetch_valid_q;
  assign dbg_req_s3  = pb_read_valid_q;
  assign dbg_req_s4  = pb_check_done;
  assign dbg_req_s5  = s3_freq.valid;
end
`endif //ICACHE_ILA

//--------------------------------------------------------------
//                      Stage 1
//--------------------------------------------------------------
logic   s1_new_request, s1_stall, s1_fetch_valid;
trsp_t  s1_tresp_d, s1_tresp_q;
inv_t   inv_d, inv_q;

//--------------------------------------------------------------
//                      Stage 2
//--------------------------------------------------------------
logic s2_dreq_valid_q, s2_stall, s2_fetch_valid_q, s2_hit_or_xcpt;
logic s2_stall_pipeline_q, s2_flush_or_kill, s2_kill_q, s2_flush_q;    
logic s2_hit, s2_match_found;
logic req_paddr_is_nc_d, req_paddr_is_nc_q;

fetch_t s2_data ;
trsp_t  s2_tresp ;


//--------------------------------------------------------------
//                      Stage 3
//--------------------------------------------------------------
logic   s3_freq_valid, s3_flush_q, s3_stall;
logic   s3_dreq_in_flight, s3_dreq_in_flight_n, s3_dreq_saving_in_pb; 
logic   s3_dreq_being_requested_d, s3_dreq_being_requested_q;
logic   pb_read_valid_d, pb_read_valid_q;
logic   pb_check_done, pb_check_in_progress;

logic    s3_fresp_prefetch_arrived; // == '1 if the dmiss is in stage3 and the fresp is also in stage3
logic    s3_fresp_while_stall;      // == '1 if the address that cause the stall on s3 is being responded (from a prefetch)

paddr_t  s3_freq_paddr; 
trsp_t   s3_tresp_q; 
freq_t   s3_freq;
drac_icache_pkg::req_ctrl_t s3_req_ctrl_d, s3_req_ctrl_q;


//--------------------------------------------------------------
//                      Stage 4
//--------------------------------------------------------------
paddr_t s4_freq_paddr_q;
logic   s4_freq_valid_q;
logic   s4_fresp_prefetch_arrived; // == '1 if the dmiss is in stage4 and the fresp has just arrived.


//--------------------------------------------------------------
//                 Stage Agnostic Signals
//--------------------------------------------------------------
// Data Request Signals.
xaddr_t vaddr_q     ;
tag_t   tag_d, tag_q;  

// Kill-related signals
logic   killed_dreq; // This signal indicates whether or not a dreq that is in the pipeline has been killed by the core or not.


// Invalidation Signals.
logic   invalidation_valid;
paddr_t invalidation_paddr;
idx_t   invalidation_idx;
`ifdef TWO_CYCLE_INV_ENABLE
tag_t   invalidation_tag;
logic   invalidation_dresp_block_s1,invalidation_dresp_block_s1_q, invalidation_dresp_block_s2;
`endif
logic   invalidation_dresp_block, invalidation_dresp_block_q, inv_replay_go;

// Prefetch Signals.
logic         prefetch_valid ;
preq_t        prefetch_req   ;      
idxfstatus_t  prefetch_id_sel;
frsp_t        prefetch_fresp_d, prefetch_fresp_q;

// NC handler signals
logic[PADDR_SIZE-1:0] nc_req_paddr;
logic nc_buffer_write, nc_buffer_read;
logic[0:0] nc_buffer_write_unpacked [0:0], nc_buffer_read_unpacked;
logic[NC_LINE_WIDTH-1:0] nc_buffer_write_chunk_unpacked [0:0];
logic[FETCH_WIDTH-1:0] nc_full_fetch;
logic nc_resp_core_valid;

// Control Signals.
drac_icache_pkg::ctrl_t  control;

// Fill Response from the L1.5.
frsp_t fresp_d, fresp_q, fresp_mem;
logic   fresp_noc_ack_q;

// Replay Signals.
logic   replay_valid, replay_dreq_valid;

// VPN and IDX of current data request.
vpn_t vpn_d, vpn_q;
idx_t idx_d, idx_q;

// Cache set index. The bits below PAGE_OFFSET are not translated, so they are taken
// from the virtual address. When a way is bigger than a page, the bits above
// PAGE_OFFSET are taken from the PPN so that each physical block maps to a single set.
localparam int unsigned IDX_PPN_BITS = (INDEX_END > PAGE_OFFSET) ? (INDEX_END - PAGE_OFFSET) : 0;
idx_t s1_vidx    ; // virtual index of the request accessing the SRAMs in stage 1
idx_t s1_idx     ; // index of the request accessing the SRAMs in stage 1
idx_t s2_idx     ; // index of the request in stage 2 (also used to fill the block)

//--------------------------------------------------------------
//                      Module-Specific
//--------------------------------------------------------------
// Fstatus Signals.
freq_status_t [FSTATUS_SIZE-1:0] fstatus ;
logic         [FSTATUS_SIZE-1:0] fstatus_prefetch;
logic         [FSTATUS_SIZE-1:0] fstatus_valid;
logic                              fstatus_full;

// Temporary registers Signals.
logic tmp_full, tmp_hit, tmp_has_dreq_n, tmp_bad_prediction;
idxfstatus_t tmp_write_idx;
nfstatus_t   address_in_flight;
frsp_t      tmp_read_block ;

// SRAM Signals.
logic  sram_disable;
nway_t sram_way_to_replace;

// Data SRAM.
idx_t         dsram_index    ; 
rdclineport_t dsram_cline    ;
nway_t        dsram_req_valid;

// Tag SRAM.
logic       tsram_write_enable, tsram_write_way_valid;
rdtagport_t tsram_ways_tag    ;
nway_t      tsram_req_valid, tsram_ways_valid;      
idx_t       tsram_index       ;
logic[ASSOCIATIVITY-1:0][TAG_DEPTH-1:0] tsram_valid_bits;
`ifdef ICACHE_RAND_REP
// Random replacement
logic lfsr_enable;
`else
// pLRU unit
logic    lru_invalidation_valid, lru_replace, lru_update;
idx_t    lru_set_index, lru_inv_set_idx;
wayidx_t way_idx_d, way_idx_q, lru_inv_way_idx;
nway_t   lru_way_valid_bits, lru_inv_valid_bits;
`endif
nway_t   way_valid_bits;

//--------------------------------------------------------------
//                      Stage 1
//--------------------------------------------------------------

assign s1_new_request   = (dreq_i.valid | ((replay_valid | inv_replay_go)  &~ s2_flush_or_kill)) &~ dreq_i.kill &~ dreq_i.flush; 
assign s1_fetch_valid   = s1_new_request &~ sram_disable ;
assign vpn_d            = dreq_i.xaddr [VADDR_SIZE-1:PAGE_OFFSET];
assign idx_d            = dreq_i.xaddr [INDEX_END-1:BLOCK_OFFSET];

// We want to stall the pipeline in case we recieve an invalidation from the memory hierarchy.
assign s1_stall       = invalidation_valid; //We should stall everytime we get a TLB_MISS too. 


icache_replace_unit #(
    .P_ASSOCIATIVITY         ( ASSOCIATIVITY     ),
    .P_WAY_DEPTH             ( WAY_DEPTH         ),
    .p_idx_t                 ( idx_t             )
) replace_unit (
    .clk_i                   ( clk_i               ),
    .rstn_i                  ( rstn_i              ),
    .flush_i                 ( s3_flush_q          ), 
    .cache_wr_ena_i          ( control.wr          ),
    .way_valid_bits_i        ( way_valid_bits      ),
    `ifdef ICACHE_RAND_REP
    .lfsr_valid_i            ( lfsr_enable ),
    `else
    .addr_i                  ( s2_idx                            ),
    .set_idx_i               ( lru_set_index                     ),
    .lru_inv_idx_i           ( lru_inv_set_idx                   ),
    .way_idx_i               ( way_idx_q                         ),  
    .lru_inv_way_idx_i       ( lru_inv_way_idx                   ),
    .lru_replace_i           ( lru_replace                       ),
    .lru_update_i            ( lru_update                        ), 
    .lru_way_valid_bits_i    ( lru_way_valid_bits                ),
    .lru_inv_valid_i         ( lru_invalidation_valid            ),
    .lru_inv_valid_bits_i    ( lru_inv_valid_bits                ),
    `endif
    .data_way_req_o          ( sram_way_to_replace )
);

data_sram #(
    .P_ASSOCIATIVITY    (ASSOCIATIVITY ),
    .P_WAY_WIDTH        (WAY_WIDTH     ),
    .P_WAY_DEPTH        (WAY_DEPTH     ),
    .p_idx_t            (idx_t                          )
) data_sram_(
    .clk_i          ( clk_i                            ),
    .req_i          ( dsram_req_valid                  ),
    .we_i           ( control.wr &~ invalidation_valid ),
    .data_i         ( fresp_mem.data                   ),
    .addr_i         ( dsram_index                      ),
    .data_o         ( dsram_cline                      ) 
);
     
tag_sram #(
    .P_ASSOCIATIVITY        (ASSOCIATIVITY ),
    .P_TAG_WIDTH            (TAG_WIDTH     ),
    .P_TAG_DEPTH            (TAG_DEPTH     )
) tag_sram_(
    .clk_i      ( clk_i                 ),  
    .rstn_i     ( rstn_i                ),  
    .flush_i    ( dreq_i.flush          ), 
    .req_i      ( tsram_req_valid       ),  
    .we_i       ( tsram_write_enable    ),
    .vbit_i     ( tsram_write_way_valid ),  
    .addr_i     ( tsram_index           ),
`ifdef TWO_CYCLE_INV_ENABLE
    .inv_clr_i  ( invalidation_compare_output ), // 2nd invalidation cycle: clear the hit way, leaving the tag port free for a fill
    .inv_idx_i  ( s2_invalidation_idx_q       ),
`else
    .inv_clr_i  ( '0                    ),       // Single-cycle invalidation clears the set through the tag port
    .inv_idx_i  ( '0                    ),
`endif //TWO_CYCLE_INV_ENABLE
    .data_i     ( tag_q                 ),
    .data_o     ( tsram_ways_tag        ),  
    .vbit_o     ( tsram_ways_valid      ),
    .vbit_tab_o ( tsram_valid_bits      )
);

logic tlb_miss_active;
reg_ff_sr #(logic) ff_tlb_miss_active ( 
  .clk (clk_i                      ), 
  .rstn(rstn_i                     ), 
  .s   (tresp_i.miss & treq_o.valid),
  .r   (tresp_i.ptw_v &~ treq_o.valid),
  .d   ('1                         ), 
  .q   (tlb_miss_active            )
);

//--------------------------------------------------------------
//                      Stage 2
//--------------------------------------------------------------

assign s2_hit_or_xcpt   = s2_hit | s2_tresp.xcpt_valid; 
assign s2_flush_or_kill = s2_flush_q | s2_kill_q; 
assign s2_hit           = s2_match_found &~ s2_tresp.miss &~ req_paddr_is_nc_d;
assign s2_stall         = s2_stall_pipeline_q &~ dreq_i.flush;
`ifdef TWO_CYCLE_INV_ENABLE
assign invalidation_dresp_block_s1 = s2_fetch_valid_q & (inv_q.paddr[PADDR_SIZE-1:BLOCK_OFFSET] == {tag_d,vaddr_q[PAGE_OFFSET-1:BLOCK_OFFSET]}) & s1_stall;
assign invalidation_dresp_block_s2 = s2_fetch_valid_q & ({s2_invalidation_tag_q,s2_invalidation_idx_q} == {tag_d,s2_idx}) & (|invalidation_compare_output) & s2_stall;
assign invalidation_dresp_block    = invalidation_dresp_block_s1 | invalidation_dresp_block_s2;
reg_ff_d #(logic ) ff_inv_dresp_blk_s1 (.clk(clk_i), .rstn(rstn_i), .d(invalidation_dresp_block_s1) , .q(invalidation_dresp_block_s1_q));
//If the invalidation-dresp collision occurs in the 1st cycle of the invalidation, we still need to wait one extra cycle in order no to collide again in the tag-writing of the invalidation.
// The blocked response is then held until no invalidation owns the SRAMs: in the 1st cycle of
// another invalidation (s1_stall) the tags are read at the invalidation's set and the data SRAM is
// not read, in its 2nd cycle (s2_stall) no fetch tag read happens; a replay in either compared the
// request's tag against the wrong tags and could return the wrong line. A kill or flush drops it.
reg_ff_d #(logic ) ff_inv_dresp_blk (.clk(clk_i), .rstn(rstn_i),
  .d(invalidation_dresp_block_s1_q | invalidation_dresp_block_s2
     | (invalidation_dresp_block_q & (s1_stall | s2_stall) &~ s2_flush_or_kill &~ dreq_i.kill &~ dreq_i.flush)),
  .q(invalidation_dresp_block_q));
assign inv_replay_go = invalidation_dresp_block_q &~ (s1_stall | s2_stall);
`else
// Only a hit has a response to block. A miss goes to the prefetch buffer and the fill path (which
// handle the invalidation themselves); replaying it as well ran a second prefetch-buffer lookup for
// the same request, whose late hit was delivered to (and written for) the next request.
assign invalidation_dresp_block = s2_fetch_valid_q & s2_hit & (inv_q.paddr[PADDR_SIZE-1:BLOCK_OFFSET] == {tag_d,vaddr_q[PAGE_OFFSET-1:BLOCK_OFFSET]}) & inv_q.valid; // We are only comparing the tag (PPN) and the block offset within the page, as we want to detect the cases where a non-aligned paddr is being invalidated.

// The replay of a response blocked by an invalidation waits while another invalidation is in
// progress: in that cycle the tag SRAM is read at the invalidation's set and the data SRAM is not
// read at all, so a replay there compared the request's tag against another set and, on a match,
// returned whatever line the data SRAM had read last.
assign inv_replay_go = invalidation_dresp_block_q &~ invalidation_valid;
reg_ff_d #(logic ) ff_inv_dresp_blk (.clk(clk_i), .rstn(rstn_i),
  .d(invalidation_dresp_block | (invalidation_dresp_block_q & invalidation_valid &~ s2_flush_or_kill &~ dreq_i.kill &~ dreq_i.flush)),
  .q(invalidation_dresp_block_q));
`endif //TWO_CYCLE_INV_ENABLE

reg_ff_d #(logic ) ff_dreq_valid ( .clk(clk_i), .rstn(rstn_i), .d(s1_new_request            ) , .q(s2_dreq_valid_q  ) ); 
reg_ff_d #(logic ) ff_reqv       ( .clk(clk_i), .rstn(rstn_i), .d(s1_fetch_valid            ) , .q(s2_fetch_valid_q ) );
reg_ff_d #(logic ) ff_flush      ( .clk(clk_i), .rstn(rstn_i), .d(dreq_i.flush              ) , .q(s2_flush_q       ) );
reg_ff_d #(logic ) ff_kill       ( .clk(clk_i), .rstn(rstn_i), .d(dreq_i.kill               ) , .q(s2_kill_q        ) );
reg_ff_d #(trsp_t) ff_trsp_s2    ( .clk(clk_i), .rstn(rstn_i), .d(s1_tresp_d                ) , .q(s1_tresp_q       ) );

reg_ff_d #(logic) ff_pipeline_stall ( 
  .clk  (clk_i                     ),
  .rstn (rstn_i                    ), 
  .d    (s1_stall                  ), 
  .q    (s2_stall_pipeline_q       )     
);

`ifdef TWO_CYCLE_INV_ENABLE
logic s2_invalidation_valid_q;
idx_t s2_invalidation_idx_q;
tag_t s2_invalidation_tag_q;
nway_t  invalidation_compare_output;

reg_ff_d #(logic) ff_invalidation_valid ( .clk(clk_i), .rstn(rstn_i), .d(invalidation_valid), .q(s2_invalidation_valid_q) );
reg_ff_d #(idx_t) ff_invalidation_idx   ( .clk(clk_i), .rstn(rstn_i), .d(invalidation_idx)  , .q(s2_invalidation_idx_q)   );
reg_ff_d #(tag_t) ff_invalidation_tag   ( .clk(clk_i), .rstn(rstn_i), .d(invalidation_tag)  , .q(s2_invalidation_tag_q)   );
`endif

logic[NUM_FETCHES_IDX-1:0] subline_idx;
assign subline_idx = (req_paddr_is_nc_q &~ s2_hit) ? {NUM_FETCHES_IDX{'0}}: vaddr_q[BLOCK_OFFSET-1:BLOCK_OFFSET-NUM_FETCHES_IDX];

icache_checker #(
    .P_BLOCKSIZE       ( BLOCK_SIZE                      ),
    .P_FETCH_WIDTH     ( FETCH_WIDTH                     ),
    .P_ASSOCIATIVITY   ( ASSOCIATIVITY                   ),
    .P_WAY_WIDTH       ( WAY_WIDTH                       ),
    .P_TAG_WIDTH       ( WAY_DEPTH                       ),
    .p_tag_t           ( tag_t                           ),
    .p_nway_t          ( nway_t                          ),
    .p_rdtagport_t     ( rdtagport_t                     ),
    .p_rdclineport_t   ( rdclineport_t                   ),
    .p_cline_t         ( cline_t                         ),
    .p_wayidx_t        ( wayidx_t                        ),
    .p_fetch_t         ( fetch_t                         )
) checker__(
    .tag_i             ( tag_d                           ),    
    .val_bit_i         ( tsram_ways_valid                ),    
    .rd_tag_i          ( tsram_ways_tag                  ),    
    .rd_data_i         ( dsram_cline                     ),    
    .req_valid_i       ( s2_dreq_valid_q                 ),
    .bypass_data_i     ( fresp_mem.data                  ),
    `ifdef TWO_CYCLE_INV_ENABLE
    .bypass_enable_i   ( control.bypass_gnt &~ s2_kill_q &~ (invalidation_dresp_block | invalidation_dresp_block_s1) ),
    `else
    .bypass_enable_i   ( control.bypass_gnt &~ s2_kill_q &~ invalidation_dresp_block ), `endif
    .fetch_idx_i       ( subline_idx                     ),
    .tlb_miss_active_i ( tlb_miss_active                 ),
    .hit_o             ( s2_match_found                  ),   
    .data_o            ( s2_data                         ),
    .way_idx_o         ( way_idx_d                       )    
);

// PMA-checks -> meant to identify if the requested address is inside a cacheable region or not. Depending on the result,
//   the request will be treated as a non-cacheable (disregarding the output of the checker), and all petition in-fly will be
//   invalidated until the meaning

logic[PADDR_SIZE-1:0] s2_req_paddr;
assign s2_req_paddr ={tag_d,vaddr_q[PAGE_OFFSET-1:BLOCK_OFFSET],{BLOCK_OFFSET{'0}}};
assign req_paddr_is_nc_d = (~s2_tresp.pma.cacheable &~ s2_tresp.miss);

reg_ff_sr #(logic) ff_req_paddr_is_nc (
  .clk (clk_i            ),
  .rstn(rstn_i           ),
  .s   (s2_dreq_valid_q  ),
  .r   ('0               ),
  .d   (req_paddr_is_nc_d),
  .q   (req_paddr_is_nc_q)
);

//--------------------------------------------------------------
//                      Stage 3
//--------------------------------------------------------------

//TODO: Check whether we need or not the invalidation_dresp_block signal to trigger the valid in the stage3.
assign s3_req_ctrl_d.valid      = ((s2_tresp.miss & s2_fetch_valid_q) | (pb_check_done & tmp_has_dreq_n &~ killed_dreq) | (req_paddr_is_nc_d & s2_fetch_valid_q)) &~ s2_flush_q &~ s2_tresp.xcpt_valid ;
assign s3_req_ctrl_d.tlbmiss    = s2_tresp.miss   ;
assign s3_req_ctrl_d.xcpt       = s2_tresp.xcpt_valid;
assign s3_req_ctrl_d.dmiss      = tmp_has_dreq_n    ;
assign s3_req_ctrl_d.flush_kill = s2_flush_or_kill  ;//dreq_i.flush | dreq_i.kill;//
assign s3_req_ctrl_d.kill       = s2_kill_q         ;
assign s3_req_ctrl_d.flush      = s2_flush_q        ;
assign s3_req_ctrl_d.nc_req     = (req_paddr_is_nc_d & s2_fetch_valid_q);

assign s3_fresp_prefetch_arrived = s3_freq_valid & (s3_freq_paddr == fstatus[prefetch_fresp_q.id].paddr) & fstatus_valid[prefetch_fresp_q.id] & prefetch_fresp_q.valid;

assign pb_read_valid_d  = s2_fetch_valid_q &~ s2_flush_q &~ s2_tresp.xcpt_valid &~ s2_tresp.miss &~ s2_hit &~ req_paddr_is_nc_d;

assign s3_freq_valid    = s3_req_ctrl_q.valid & s3_req_ctrl_q.dmiss &~ s3_req_ctrl_q.tlbmiss;// &~ (pb_check_in_progress | pb_check_done);
assign s3_freq_paddr    = control.nc_grant ? nc_req_paddr : {tag_d, vaddr_q[PAGE_OFFSET-1:BLOCK_OFFSET],{BLOCK_OFFSET{1'b0}}};

//--------------------------------------------------------------
//                      Stage 3
//--------------------------------------------------------------


// Filling request to L2
assign s3_freq.valid    = control.freq_gnt | (prefetch_valid &~ (s3_freq_valid &~ tmp_hit));
assign s3_freq.paddr    = (prefetch_valid & (~(s3_freq_valid & (~tmp_hit)))) ? prefetch_req.paddr : s3_freq_paddr ;
assign s3_freq.id       = prefetch_id_sel                                                                         ;
assign s3_freq.prefetch = (prefetch_valid & (~(s3_freq_valid & (~tmp_hit))))                                      ;
assign s3_freq.nc_req   = control.nc_grant;

assign s3_dreq_being_requested_d = (s3_freq_paddr == freq_o.paddr) & s3_freq_valid & freq_o.valid & freq_o.prefetch ;
assign s3_fresp_while_stall       = s3_stall & fresp_i.valid & (fstatus[fresp_i.id].paddr == s3_freq_paddr);

reg_ff_d  #(logic       ) pb_read_valid_reg ( .clk(clk_i), .rstn(rstn_i), .d(pb_read_valid_d), .q(pb_read_valid_q  ) );
reg_ff_d  #(logic       ) ff_flush3         ( .clk(clk_i), .rstn(rstn_i), .d(s2_flush_q)     , .q(s3_flush_q       ) );
reg_ff_d  #(trsp_t      ) ff_s3_tresp       ( .clk(clk_i), .rstn(rstn_i), .d(s2_tresp)       , .q(s3_tresp_q       ) );
reg_ff_d  #(drac_icache_pkg::req_ctrl_t  ) ff_s3_req_ctrl    ( .clk(clk_i), .rstn(rstn_i), .d(s3_req_ctrl_d)  , .q(s3_req_ctrl_q)     );

reg_ff_sr #(logic      ) ff_s3_dreq_being_requested ( .clk(clk_i), .rstn(rstn_i), 
.s(s3_dreq_being_requested_d),  // Set 
.r(fresp_noc_ack_q),            // Clear
.d(s3_dreq_being_requested_d), .q(s3_dreq_being_requested_q) );

// ToDo change the prefetch buffer to the second stage, as to implement it faster I have done it on the 3rd
prefetch_buffer #(
    .P_PB_ASSOCIATIVITY         ( PB_ASSOCIATIVITY      ),
    .P_WAY_WIDTH                ( WAY_WIDTH             ),
    .P_N_PB_DBLOCK              ( N_PB_DBLOCK           ),
    .P_FSTATUS_SIZE             ( FSTATUS_SIZE          ),
    .p_paddr_t                  ( paddr_t               ),
    .p_idxfstatus_t             ( idxfstatus_t          ),
    .p_frsp_t                   ( frsp_t                ),
    .p_freq_status_t            ( freq_status_t         )
) pref_buf_ (
    .clk_i                      ( clk_i                 ),  
    .rstn_i                     ( rstn_i                ),
    .flush_i                    ( dreq_i.flush          ),
    /* It is important that, for the prefetch_buffer module, 
        we provide the registered kill signal, as the kill 
        signal may be timing-compromised, and there is no 
        timeliness criticallity surrounding the prefetch_buffer.*/
    .kill_i                     ( s2_kill_q             ), 

    // Writing Interface.
    .write_fstatus_valid_i      ( fstatus_valid         ),
    .write_fstatus_i            ( fstatus               ),
    .write_fresp_fstatus_idx_i  ( tmp_write_idx         ),
    .write_pref_fresp_i         ( prefetch_fresp_q      ),

    // Invalidation Interface
    .inv_val_i                  ( invalidation_valid    ),
    .inv_paddr_i                ( invalidation_paddr    ),

    // Reading Interface
    .read_i_valid               ( pb_read_valid_q       ),
    .read_i_paddr               ( s3_freq_paddr         ),
    .match_available_n_o        ( tmp_has_dreq_n        ),
    .match_block_o              ( tmp_read_block        ),
    .match_saving_o             ( s3_dreq_saving_in_pb  ),
    .match_check_in_progress_o  ( pb_check_in_progress  ),
    .match_check_done_o         ( pb_check_done         ),
    
    // Control signals
    .tmp_full_o                 ( tmp_full              ),

    .dmiss_stage4_fresp_stage3_i( s4_fresp_prefetch_arrived )
);

assign  tmp_bad_prediction  = pb_check_done & tmp_has_dreq_n & (~|address_in_flight);

icache_ctrl #(
    .FETCH_SIZE                 ( FETCH_REQ_SIZE                                                ),
    .NC_LINE_WIDTH              ( NC_LINE_WIDTH                                                 ),
    .PADDR_SIZE                 ( PADDR_SIZE                                                    ),
    .p_freq_t                   ( freq_t                                                        )
) icache_ctrl (
    .clk_i                      ( clk_i                                                         ),
    .rstn_i                     ( rstn_i                                                        ),

    // Control Interface.   
    .kill_i                     ( dreq_i.kill                                                   ),
    .req_ctrl_i                 ( s3_req_ctrl_q                                                 ),
    .dreq_in_flight_i           ( s3_dreq_in_flight                                             ),
    .dreq_being_requested_i     ( s3_dreq_being_requested_d                                     ),
    .dreq_prefetch_arrived_i    ( s3_fresp_prefetch_arrived                                     ),
    .dreq_fill_sent_n           ( tmp_has_dreq_n & s3_dreq_in_flight_n & ~s3_dreq_saving_in_pb  ),
    .dreq_in_tmp_i              ( tmp_hit                                                       ),
    .fresp_mem_valid_i          ( fresp_mem.valid &~ fresp_mem.inv.valid                        ),
    .freq_sending_i             ( freq_o                                                        ),
    .s2_flush_signal            ( s2_flush_q                                                    ),
    .s2_kill_signal             ( s2_kill_q                                                     ),
    .pb_check_in_progress_i     ( pb_check_in_progress                                          ),
    .pb_check_done_i            ( pb_check_done                                                 ),
    .control_o                  ( control                                                       ),    

    // Fstatus Interface.
    .fstatus_full_i             ( fstatus_full                                                  ),

    // NoC Interface.
    .fill_noc_ack_i             ( fresp_i.noc_ack                                               ), 

    // Prefetch Interface.
    .prefetch_req_ready_i       ( prefetch_req.valid                                            ),

    // NC requests Inteface.
    .nc_req_valid_i             ( req_paddr_is_nc_d  ),
    .nc_block_req_paddr_i       ( {tag_d, vaddr_q[PAGE_OFFSET-1:0]}),
    .nc_subline_paddr_o         ( nc_req_paddr       ),
    .nc_buffer_write_o          ( nc_buffer_write    ),
    .nc_buffer_read_o           ( nc_buffer_read     ),
    .nc_resp_core_valid_o       ( nc_resp_core_valid ),
    // Interface with the TLB.                        
    .xcpt_valid_i               ( s3_tresp_q.xcpt_valid                                         ),
    .ptw_valid_i                ( s3_tresp_q.ptw_v                                              ),

    // Miscellaneous.
    .invalidation_in_progress_i ( invalidation_valid 
                                  `ifdef TWO_CYCLE_INV_ENABLE
                                  | s2_invalidation_valid_q  
                                  `endif //TWO_CYCLE_INV_ENABLE
                                  ),
    .sram_disable_o             ( sram_disable                                                  ),  
    `ifdef ICACHE_RAND_REP
    .lfsr_valid_o               ( lfsr_enable                                                   ),
    `endif
    .replay_valid_o             ( replay_valid                                                  ),   
    .miss_o                     ( imiss_time_pmu_o                                              ), // PMU
    .miss_kill_o                ( imiss_kill_pmu_o                                              ), // PMU     
    .replay_dreq_valid_o        ( replay_dreq_valid                                             )
);  

if(FETCH_WIDTH > NC_LINE_WIDTH) begin: multiple_ncline_withing_cline

assign nc_buffer_write_unpacked[0]       = nc_buffer_write                  ;
assign nc_buffer_read_unpacked[0]        = nc_buffer_read                   ;
assign nc_buffer_write_chunk_unpacked[0] = fresp_mem.data[NC_LINE_WIDTH-1:0];

nic_buffer #(
  .P_NC_PCK_WIDTH    ( NC_LINE_WIDTH                    ),
  .P_FETCH_WIDTH     ( FETCH_WIDTH                      ),
  .P_NUM_NC_PER_LINE ( FETCH_WIDTH/NC_LINE_WIDTH        )
) nc_buffer_inst (
  .clk_i             ( clk_i                            ),
  .rstn_i            ( rstn_i                           ),
  .flush_i           ( s2_fetch_valid_q | dreq_i.flush  ),
  .write_nc_pckt_i   ( nc_buffer_write                  ),
  .nc_pckt_i         ( fresp_mem.data[NC_LINE_WIDTH-1:0]),
  .read_nc_pckt_i    ( nc_buffer_read                   ),
  .cline_o           ( nc_full_fetch                    )
);

end
else begin
assign nc_buffer_write_unpacked[0]       = nc_buffer_write                  ;
assign nc_buffer_read_unpacked[0]        = nc_buffer_read                   ;
assign nc_buffer_write_chunk_unpacked[0] = fresp_mem.data[NC_LINE_WIDTH-1:0];

assign nc_full_fetch = fresp_mem.data[FETCH_WIDTH-1:0];

end


degree_t csr_degree_d, csr_degree_q;
generate
    if(CSR_PREFETCHER_BITS >= DEGREE_IDX) begin //more_equal_csr_than_degree_bits
        // In this ternary we check wether the value of degree specified in the CSR is bigger than the maximum value accepted by the instance of the prefetcher. If so, the maximum value of degree is setted (all 1s).
        assign csr_degree_d = (|csr_degree_i[DEGREE_IDX+:(CSR_PREFETCHER_BITS-DEGREE_IDX)]) ? '1 : csr_degree_i[DEGREE_IDX-1:0];
    end
    else begin //less_csr_than_degree_bits
        assign csr_degree_d = {{(CSR_PREFETCHER_BITS-DEGREE_IDX){1'b0}},csr_degree_i};
    end
endgenerate

reg_ff_d #(degree_t) csr_degree_ff(.clk(clk_i),.rstn(rstn_i), .d(csr_degree_d), .q(csr_degree_q));

prefetch #(
    .P_FSTATUS_SIZE         ( FSTATUS_SIZE        ),
    .P_N_PB_DBLOCK          ( N_PB_DBLOCK         ),
    .P_PFETCH_OFF           ( PFETCH_OFF          ),
    .P_PAGE_OFFSET          ( PAGE_OFFSET         ),
    .P_DEGREE               ( DEGREE              ),
    .p_degree_t             ( degree_t            ),
    .p_freq_t               ( freq_t              ), 
    .p_frsp_t               ( frsp_t              ), 
    .p_paddr_t              ( paddr_t             ), 
    .p_freq_status_t        ( freq_status_t       ),
    .p_preq_t               ( preq_t              ), 
    .p_tag_t                ( tag_t               )
) prefetch__ (      
    .clk_i                   ( clk_i                                  ),
    .rstn_i                  ( rstn_i                                 ),
    .flush_i                 ( dreq_i.flush                           ),

    // Data Request Interface.
    .freq_i                  ( freq_o                                 ),
    .dreq_valid_i            ( (s3_freq_valid  | replay_dreq_valid ) &~ req_paddr_is_nc_q),
    .dreq_paddr_i            ( s3_freq_paddr                          ),
    .dreq_in_flight_o        ( s3_dreq_in_flight                      ),
    .dreq_in_flight_n_o      ( s3_dreq_in_flight_n                    ),

    // Fstatus Interface.
    // A block served by the prefetch buffer (tmp_read_block, id 0) completes no fill request: counting
    // it freed fstatus entry 0 while a demand fill was still in flight there, and the reused id
    // then had two fills outstanding.
    .fstatus_comp_i          ( fresp_mem.valid &~ fresp_mem.inv.valid &~ tmp_read_block.valid ),
    .fstatus_comp_id_i       ( fresp_mem.id                           ),
    .fstatus_o               ( fstatus                                ),
    .fstatus_valid_o         ( fstatus_valid                          ),
    .fstatus_prefetch_o      ( fstatus_prefetch                       ),
    .fstatus_full_o          ( fstatus_full                           ),
    .dreq_being_requested_i  ( s3_dreq_being_requested_d              ),

    // Fstatus Interface.
    .tmp_full_i              ( tmp_full                               ),

    .tmp_has_dreq_n_i        ( tmp_has_dreq_n                         ),
    .tmp_bad_prediction_i    ( tmp_bad_prediction                     ),

    .tmp_address_in_flight_o ( address_in_flight                      ),
    .tmp_prefetch_idx_o      ( tmp_write_idx                          ),

    // NOC Interface.
    .noc_fresp_i             ( prefetch_fresp_q                       ),
    .noc_ack_i               ( fresp_i.noc_ack                        ),

    // Prefetch Interface.
    .prefetch_grant_i        ( control.pfreq_gnt                      ),
    .prefetch_req_o          ( prefetch_req                           ),
    .prefetch_id_sel_o       ( prefetch_id_sel                        ),

    // CSR prefetch control interface
    .csr_degree_i            ( csr_degree_q                           ),

    // Miscellaneous.
    .s3_stall_o              ( s3_stall                               )
);

//--------------------------------------------------------------
//                      Stage 4
//--------------------------------------------------------------

assign s4_fresp_prefetch_arrived = s4_freq_valid_q & (s4_freq_paddr_q == fstatus[prefetch_fresp_q.id].paddr) & fstatus_valid[prefetch_fresp_q.id] & prefetch_fresp_q.valid;

reg_ff_d #(paddr_t) ff_s4_freq_paddr ( .clk(clk_i), .rstn(rstn_i), .d(s3_freq_paddr), .q(s4_freq_paddr_q) );
reg_ff_d #(logic  ) ff_s4_freq_valid ( .clk(clk_i), .rstn(rstn_i), .d(s3_freq_valid), .q(s4_freq_valid_q) );

//--------------------------------------------------------------
//                    TLB Communication
//--------------------------------------------------------------


generate
  if(ITLB_CYCLE == 0) begin
    assign treq_o.xaddr = dreq_i.valid? dreq_i.xaddr : vaddr_q ;
    assign treq_o.valid = (dreq_i.valid &~ dreq_i.kill &~ dreq_i.flush) | (replay_valid | inv_replay_go &~ dreq_i.kill);

    assign s1_tresp_d.ptw_v      = (treq_o.valid  | (tresp_i.ptw_v & tlb_miss_active)) ? tresp_i.ptw_v      : '0 ;
    assign s1_tresp_d.ppn        = (treq_o.valid  | (tresp_i.ptw_v & tlb_miss_active)) ? tresp_i.ppn        : '0 ;
    assign s1_tresp_d.xcpt_valid = (treq_o.valid  | (tresp_i.ptw_v & tlb_miss_active)) ? tresp_i.xcpt_valid : '0 ;
    assign s1_tresp_d.xcpt_cause = (treq_o.valid  | (tresp_i.ptw_v & tlb_miss_active)) ? tresp_i.xcpt_cause : `ICACHE_PKG_NAME::XCPT_TYPE'(0) ;
    assign s1_tresp_d.guest_ppn  = (treq_o.valid  | (tresp_i.ptw_v & tlb_miss_active)) ? tresp_i.guest_ppn : '0 ;
    assign s1_tresp_d.guest_implicit = (treq_o.valid  | (tresp_i.ptw_v & tlb_miss_active)) ? tresp_i.guest_implicit : '0 ;
    assign s1_tresp_d.guest_pte_off  = (treq_o.valid  | (tresp_i.ptw_v & tlb_miss_active)) ? tresp_i.guest_pte_off  : '0 ;
    assign s1_tresp_d.guest_xcpt_valid = (treq_o.valid  | (tresp_i.ptw_v & tlb_miss_active)) ? tresp_i.guest_xcpt_valid : '0 ;
    assign s1_tresp_d.guest_xcpt_cause = (treq_o.valid  | (tresp_i.ptw_v & tlb_miss_active)) ? tresp_i.guest_xcpt_cause : `ICACHE_PKG_NAME::XCPT_TYPE'(0) ;
    assign s1_tresp_d.pma        = (treq_o.valid  | (tresp_i.ptw_v & tlb_miss_active)) ? tresp_i.pma        : '0 ;
    assign s1_tresp_d.miss       = tresp_i.miss & treq_o.valid     ;

    
    assign s2_tresp = s1_tresp_q;
  end
  else begin
    assign treq_o.xaddr = vaddr_q ;
    assign treq_o.valid = s2_dreq_valid_q ;

    // translation response (either normal or from a replay) OR forward the ptw_v to the FSM
    assign s2_tresp.ptw_v      = (treq_o.valid  | (tresp_i.ptw_v & tlb_miss_active)) ? tresp_i.ptw_v      : '0 ;
    assign s2_tresp.ppn        = (treq_o.valid  | (tresp_i.ptw_v & tlb_miss_active)) ? tresp_i.ppn        : '0 ;
    assign s2_tresp.xcpt_valid = (treq_o.valid  | (tresp_i.ptw_v & tlb_miss_active)) ? tresp_i.xcpt_valid : '0 ;
    assign s2_tresp.xcpt_cause = (treq_o.valid  | (tresp_i.ptw_v & tlb_miss_active)) ? tresp_i.xcpt_cause : `ICACHE_PKG_NAME::XCPT_TYPE'(0) ;
    assign s2_tresp.guest_ppn = (treq_o.valid  | (tresp_i.ptw_v & tlb_miss_active)) ? tresp_i.guest_ppn : '0 ;
    assign s2_tresp.guest_implicit = (treq_o.valid  | (tresp_i.ptw_v & tlb_miss_active)) ? tresp_i.guest_implicit : '0 ;
    assign s2_tresp.guest_pte_off  = (treq_o.valid  | (tresp_i.ptw_v & tlb_miss_active)) ? tresp_i.guest_pte_off  : '0 ;
    assign s2_tresp.guest_xcpt_valid = (treq_o.valid  | (tresp_i.ptw_v & tlb_miss_active)) ? tresp_i.guest_xcpt_valid : '0 ;
    assign s2_tresp.guest_xcpt_cause = (treq_o.valid  | (tresp_i.ptw_v & tlb_miss_active)) ? tresp_i.guest_xcpt_cause : `ICACHE_PKG_NAME::XCPT_TYPE'(0) ;
    assign s2_tresp.pma        = (treq_o.valid  | (tresp_i.ptw_v & tlb_miss_active)) ? tresp_i.pma        : '0 ;
    assign s2_tresp.miss       = tresp_i.miss & treq_o.valid     ;
    
    assign s1_tresp_d = '0;
  end
endgenerate

//--------------------------------------------------------------
//                  Response to Core
//--------------------------------------------------------------

// Response to core 
assign dresp_o.valid       = ((s2_hit & (s2_dreq_valid_q)) | (control.bypass_gnt &~ s2_kill_q) | (nc_resp_core_valid &~ s2_kill_q) | (s2_tresp.xcpt_valid & s2_fetch_valid_q)) &~ invalidation_dresp_block;       
assign dresp_o.data        = (nc_resp_core_valid &~ s2_kill_q) ? nc_full_fetch : s2_data ; 
assign dresp_o.xaddr       = vaddr_q     ;
assign dresp_o.xcpt_valid  = (s2_tresp.xcpt_valid & s2_fetch_valid_q);
assign dresp_o.xcpt_cause  = (s2_tresp.xcpt_valid & s2_fetch_valid_q) ? s2_tresp.xcpt_cause  : `ICACHE_PKG_NAME::XCPT_TYPE'(0);
// Not ready while a response blocked by an invalidation waits for its replay (invalidation_dresp_block_q):
// a new request accepted in the replay cycle entered stage 1 together with the replay, the SRAMs were
// read at the replay's set (idx_q) but vaddr_q and the TLB tag came from the new request, so a tag
// match in that set returned the line of another index to the core (and the replayed request was lost).
assign dresp_o.ready       = (s1_stall | s2_stall | invalidation_dresp_block_q) ? '0 : ((s2_dreq_valid_q) ? (s2_hit | (s2_tresp.xcpt_valid & s2_fetch_valid_q)) : control.ready);
assign dresp_o.pma         = tresp_i.pma;
assign dresp_o.nc_resp     = dresp_o.valid & nc_buffer_read &~ (dreq_i.kill | dreq_i.flush);
assign dresp_o.guest_ppn   = (s2_tresp.guest_xcpt_valid & s2_fetch_valid_q) ? s2_tresp.guest_ppn  : '0;
assign dresp_o.guest_implicit = (s2_tresp.guest_xcpt_valid & s2_fetch_valid_q) & s2_tresp.guest_implicit;
assign dresp_o.guest_pte_off  = (s2_tresp.guest_xcpt_valid & s2_fetch_valid_q) ? s2_tresp.guest_pte_off : '0;
assign dresp_o.guest_xcpt_valid  = (s2_tresp.guest_xcpt_valid & s2_fetch_valid_q);
assign dresp_o.guest_xcpt_cause  = (s2_tresp.guest_xcpt_valid & s2_fetch_valid_q) ? s2_tresp.guest_xcpt_cause  : `ICACHE_PKG_NAME::XCPT_TYPE'(0);

//--------------------------------------------------------------
//                  Invalidation Signals
//--------------------------------------------------------------
always_comb begin: set_inv
  inv_d.valid = fresp_i.valid & fresp_i.inv.valid;
  inv_d.paddr =(fresp_i.valid & fresp_i.inv.valid) ? fresp_i.inv.paddr : '0;
end

`ifdef DEBUG_TEST_INVAL_ICACHE
// These signals are determined by the manycore_top.tmp.v, generated by manycore_top.v.pyv
logic   debug_inval_val_d, debug_inval_val_q     ;
paddr_t debug_inval_paddr_d, debug_inval_paddr_q   ;

paddr_t prev_addr;
logic goforit; 
logic[5:0] aux_sum_d, aux_sum_q;
assign aux_sum_d = fresp_i.valid ? (aux_sum_q + 1) : aux_sum_q ;

reg_ff_sr #(paddr_t) prev_addr_ff(.clk(clk_i),.rstn(rstn_i),.s(fresp_i.valid),.r('0),.d(fstatus[fresp_i.id].paddr),.q(prev_addr));
reg_ff_sr #(logic[5:0]) aux_sum_inval(.clk(clk_i),.rstn(rstn_i),.s(fresp_i.valid),.r(debug_inval_val_q),.d(aux_sum_d),.q(aux_sum_q));

assign goforit = (aux_sum_q >= 6'd4);

assign debug_inval_val_d   = goforit ? fresp_i.valid : '0;
assign debug_inval_paddr_d = debug_inval_val_d ? prev_addr : '0;
// The following signals are meant to avoid errors by QuestaSim, as it has problems accessing structures from the manycore_top.tmp.v
wire debug_fresp_i_valid, debug_fresp_i_inv_valid, debug_control_wr;

assign  debug_fresp_i_valid     = fresp_i.valid     ;
assign  debug_fresp_i_inv_valid = fresp_i.inv.valid ;
assign  debug_control_wr        = control.wr        ;

reg_ff_d #(logic) reg_inval_val     (.clk(clk_i), .rstn(rstn_i), .d(debug_inval_val_d), .q(debug_inval_val_q));
reg_ff_d #(paddr_t) reg_inval_paddr (.clk(clk_i), .rstn(rstn_i), .d(debug_inval_paddr_d), .q(debug_inval_paddr_q));

// ToDo think maybe we should register this input and/or take it from the already registered value (also so we follow the specification where a fresp can never go with an invalidation, but they can arrive in different cycles)

assign invalidation_valid   = (inv_q.valid) ? !dreq_i.flush : debug_inval_val_q;
assign invalidation_paddr   = (inv_q.valid) ?  inv_q.paddr : debug_inval_paddr_q                               ;
`else
assign invalidation_valid   = (inv_q.valid) &~ dreq_i.flush;
assign invalidation_paddr   = (inv_q.paddr)                                ;
`endif

assign invalidation_idx     = invalidation_paddr[INDEX_END-1:BLOCK_OFFSET]   ;
`ifdef TWO_CYCLE_INV_ENABLE
assign invalidation_tag     = invalidation_paddr[PAGE_OFFSET+TAG_WIDTH-1:PAGE_OFFSET]; // The stored tag is the PPN

for (genvar i = 0; i < ASSOCIATIVITY; i++) begin: inv_cmp_out_for
    assign invalidation_compare_output[i] = (s2_invalidation_valid_q & tsram_ways_valid[i]) ? (tsram_ways_tag[i] == s2_invalidation_tag_q) : '0;
end
`endif //TWO_CYCLE_INV_ENABLE


//--------------------------------------------------------------
//                     SRAM Signals
//--------------------------------------------------------------

// Data and Tag SRAM index.
// Assuming when we replay the SRAMs are not written
assign s1_vidx = (replay_valid | inv_replay_go) ? idx_q : dreq_i.xaddr[INDEX_END-1:BLOCK_OFFSET];

generate
  if (IDX_PPN_BITS > 0) begin: idx_from_ppn
    // The upper index bits come from the translation of the request in stage 1 (ITLB_CYCLE == 0),
    // and from the registered PPN (tag) for the request in stage 2.
    assign s1_idx = {tresp_i.ppn[IDX_PPN_BITS-1:0], s1_vidx[PAGE_OFFSET-BLOCK_OFFSET-1:0]};
    assign s2_idx = {tag_d[IDX_PPN_BITS-1:0], vaddr_q[PAGE_OFFSET-1:BLOCK_OFFSET]};
  end
  else begin: idx_from_page_offset
    assign s1_idx = s1_vidx;
    assign s2_idx = vaddr_q[INDEX_END-1:BLOCK_OFFSET];
  end
endgenerate

assign dsram_index = (control.wr &~ (replay_valid | inv_replay_go)) ? s2_idx : s1_idx;
`ifdef TWO_CYCLE_INV_ENABLE
// 1st invalidation cycle (s1_stall): the invalidation reads the tags of its set.
// 2nd invalidation cycle (s2_stall): the valid bit is cleared through tag_sram inv_clr_i/inv_idx_i, so the tag port
// only serves a fill write arriving in that cycle (sram_way_to_replace is '0 without a fill); no fetch reads.
assign tsram_index           = s1_stall ? invalidation_idx : dsram_index ;
assign tsram_req_valid       = s1_stall ? '1 : s2_stall ? sram_way_to_replace : (s1_fetch_valid) ? '1 : sram_way_to_replace ;
assign tsram_write_enable    = s1_stall ? '0 : (tsram_write_way_valid &~ invalidation_dresp_block)    ;
`else
assign tsram_index           = invalidation_valid ? invalidation_idx : dsram_index ;
assign tsram_req_valid       = invalidation_valid ? '1 : (s1_fetch_valid) ? '1 : sram_way_to_replace ;
assign tsram_write_enable    = invalidation_valid ? '1 : (tsram_write_way_valid &~ invalidation_dresp_block); // Beforehand the write_enable was directly tsram_write_way_valid, so now just in case we have an invalidation we keep it the same way
`endif //TWO_CYCLE_INV_ENABLE

// data and tag read/writes - valid request for each way 
assign dsram_req_valid       = invalidation_valid ? '0 : (s1_fetch_valid) ? '1 : sram_way_to_replace ; // When treating an invalidation we don't want to access the DATA SRAMS, therefore we might find a corner case here
assign tsram_write_way_valid = invalidation_valid ? '0 : control.wr &~ s3_req_ctrl_q.flush          ;


//--------------------------------------------------------------
//                   Prefetch Signals
//--------------------------------------------------------------

assign prefetch_valid             = control.pfreq_gnt & prefetch_req.valid;
assign prefetch_fresp_d.inv       = (fstatus_prefetch[fresp_i.id] & ((~fresp_i.inv.valid) & (~s3_fresp_while_stall)))? fresp_i.inv : '0 ;
assign prefetch_fresp_d.data      = (fstatus_prefetch[fresp_i.id] & ((~fresp_i.inv.valid) & (~s3_fresp_while_stall)))? fresp_i.data : '0 ;
assign prefetch_fresp_d.id        = (fstatus_prefetch[fresp_i.id] & ((~fresp_i.inv.valid) & (~s3_fresp_while_stall)))? fresp_i.id : '0 ;
assign prefetch_fresp_d.noc_ack   = (fstatus_prefetch[fresp_i.id] & ((~fresp_i.inv.valid) & (~s3_fresp_while_stall)))? fresp_i.noc_ack : '0 ;
assign prefetch_fresp_d.valid     = (fstatus_prefetch[fresp_i.id] & ((~fresp_i.inv.valid) & (~s3_fresp_while_stall)))? fresp_i.valid &~ fresp_i.inv.valid : '0 ;

reg_ff_d #(frsp_t) ff_prefetch_fresp ( .clk(clk_i), .rstn(rstn_i), .d(prefetch_fresp_d), .q(prefetch_fresp_q) );

//--------------------------------------------------------------
//                   Replacement signals
//--------------------------------------------------------------

for (genvar i = 0; i < ASSOCIATIVITY; i++) begin
    assign way_valid_bits[i] = tsram_valid_bits[i][s2_idx];
end

`ifndef ICACHE_RAND_REP // LRU replacement
for (genvar i = 0; i < ASSOCIATIVITY; i++) begin
    assign lru_inv_valid_bits[i] = tsram_valid_bits[i][lru_inv_set_idx];
end

`ifdef TWO_CYCLE_INV_ENABLE // LRU + two cycle invalidations
assign lru_invalidation_valid = s2_invalidation_valid_q & (|invalidation_compare_output);
assign lru_inv_set_idx = s2_invalidation_idx_q;
icache_tzc_idx #(
  .P_ASSOCIATIVITY(ASSOCIATIVITY    )
) lru_inv_way_to_idx (
  .in_i(invalidation_compare_output ),
  .way_o(lru_inv_way_idx            )
);
`else // LRU single cycle invalidation
assign lru_invalidation_valid = invalidation_valid;
assign lru_inv_set_idx = invalidation_idx;
assign lru_inv_way_idx = '1;
`endif //ICACHE_RAND_REP

// assign lru_inv_way_idx = $clog2(invalidation_compare_output);
assign lru_replace = tsram_write_way_valid;
assign lru_update = ~s3_req_ctrl_q.dmiss;

reg_ff_d #(idx_t)    ff_idx3    (.clk(clk_i), .rstn(rstn_i), .d(s2_idx                           ), .q(lru_set_index     ) );
reg_ff_d #(nway_t)   ff_vbits   (.clk(clk_i), .rstn(rstn_i), .d(way_valid_bits                   ), .q(lru_way_valid_bits) );
reg_ff_d #(wayidx_t) ff_way_idx (.clk(clk_i), .rstn(rstn_i), .d(way_idx_d                        ), .q(way_idx_q         ) );
`endif

//--------------------------------------------------------------
//                 Miscellaneous Signals
//--------------------------------------------------------------

assign tag_d     = (s2_fetch_valid_q &~ s2_tresp.miss) ? s2_tresp.ppn : tag_q ;
assign fresp_d   = (s4_fresp_prefetch_arrived) ? prefetch_fresp_q : ((fstatus_prefetch[fresp_i.id] &~ s3_fresp_while_stall) ? '0 : fresp_i );
assign tmp_hit   = tmp_read_block.valid;
assign fresp_mem = tmp_read_block.valid ? tmp_read_block : fresp_q ;

reg_ff_d    #(frsp_t    ) ff_fresp          ( .clk(clk_i), .rstn(rstn_i), .d(fresp_d),         .q(fresp_q)         );
reg_ff_d    #(inv_t     ) ff_inv            ( .clk(clk_i), .rstn(rstn_i), .d(inv_d  ),         .q(inv_q  )         );
reg_ff_d    #(logic     ) ff_fill_noc_ack   ( .clk(clk_i), .rstn(rstn_i), .d(fresp_i.noc_ack), .q(fresp_noc_ack_q) );
reg_ff_d    #(tag_t     ) ff_reg_tag        ( .clk(clk_i), .rstn(rstn_i), .d(tag_d), .q(tag_q) );
reg_ff_sr   #(logic     ) ff_killed_dreq    ( .clk(clk_i), .rstn(rstn_i), .s(dreq_i.kill | dreq_i.flush) , .r(dreq_i.valid), .d(1'b1)        , .q(killed_dreq) );
// vpn_q/idx_q belong to the request in the pipeline: load them on a new core request only. A
// replay (after a TLB miss, or after an invalidation blocked the response) is also an
// s1_new_request, but dreq_i.xaddr then carries whatever the core presents with valid low (its next
// pc), and loading it here made the following replay read the tag/data SRAMs at that pc's set:
// with a tag match (same page) the core got the block of another line, e.g. the next one.
reg_ff_sr   #(vpn_t     ) ff_vpn            ( .clk(clk_i), .rstn(rstn_i), .s(s1_new_request & dreq_i.valid) , .r('0          ), .d(vpn_d)       , .q(vpn_q  ) ); 
reg_ff_sr   #(idx_t     ) ff_idx            ( .clk(clk_i), .rstn(rstn_i), .s(s1_new_request & dreq_i.valid) , .r('0          ), .d(idx_d)       , .q(idx_q  ) ); 
reg_ff_sr   #(xaddr_t   ) ff_vaddr          ( .clk(clk_i), .rstn(rstn_i), .s(dreq_i.valid  ) , .r(dreq_i.kill ), .d(dreq_i.xaddr), .q(vaddr_q) );
reg_ff_sr   #(freq_t    ) s3_s4_sr_reg      ( .clk(clk_i), .rstn(rstn_i), .s((control.freq_gnt | prefetch_valid) &~ freq_o.valid), .r(fresp_i.noc_ack), .d(s3_freq), .q(freq_o) );

// If we are sending a request (freq_o.valid), we must wait to receive the noc_ack to send another one. If we don't receive it and change te value of freq_o, errors might arise.
endmodule
