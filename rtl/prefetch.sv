/* -----------------------------------------------
 * Project Name   : DRAC
 * File           : prefetch.sv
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

module prefetch 
    import drac_icache_pkg::*;
(
    input  logic        clk_i                   ,  
    input  logic        rstn_i                  ,
    input  freq_t       freq_i                  , // last fill request donei to L2
`ifdef PITON_LAGARTO_TILE         
    input  logic        noc_req_ack_i           , // the prefetch request has been accepted by the NoC
    input  logic        fill_ack_i              , // a request has been sent - from ctrl
    input  logic        req_grant_i             , // prefetch request accepted by ctrl 
`endif 
    input  frsp_t       fresp_pref_i            , // block prefetched 
    input  logic        alloc_verify_valid_i    , // verify if the request has been prefetched
    input  paddr_t      alloc_verify_paddr_i    ,
    input  logic        fill_mem_done_i         , // a memory block has been loaded in the memory
    input  logic        fill_mem_id_i           , // id of the memory block loaded in memory
    output logic        req_isnt_prefetched_o   ,
    output logic        req_isnt_infly_o        ,
    output preq_t       prefetch_req_o          ,
    output frsp_t       prefetch_mblock_rsp_o   ,
    output idxfstatus_t req_id_sel_o            ,
    output freq_status_t [FSTATUS_SIZE-1:0] fstatus_o 
);

freq_status_t [FSTATUS_SIZE-1:0] fstatus_q          ;
paddr_t       [N_TMP_DBLOCK-1:0] tmp_dblock_paddr_q ;

logic fstatus_free         ;
logic fill_req_valid       ;
logic dblock0_flush        ;
logic datablock_required   ;
logic datablock_required_q ;
logic buf0_paddr_match     ; 
logic buf1_paddr_match     ;
logic bad_prediction       ;
logic fstatus_valid_d      ;

`ifdef PITON_LAGARTO_TILE         
logic pref_valid_q ;
`endif // PITON_LAGARTO_TILE

idxdblock_t     dblock_sel            ;
ndblock_t       dblock_set            ;
ndblock_t       tmp_dblock_valid_q    ; 
datablock_t     tmp_dblock_q          ;
paddr_t         last_req_paddr_q      ;
idxfstatus_t    fstatus_sel           ;
freq_status_t   fstatus_d             ;
nfstatus_t      fstatus_bussy         ;
nfstatus_t      fstatus_req           ;
nfstatus_t      fstatus_modify        ;
nfstatus_t      fstatus_sel_oh        ;
nfstatus_t      fstatus_sel_zero      ;
nfstatus_t      fresp_ready           ;
nfstatus_t      prefet_ready          ;
nfstatus_t      prefetch_is_infly     ;
nfstatus_t      prefetch_infly        ;
nfstatus_t      clean_fsts            ;
nfstatus_t      miss_is_infly         ;
nfstatus_t      fstatus_valid_q       ;
idxfstatus_t    prefet_sel            ;
cnt_chunk_t     cnt_chunk_q           ;

assign fstatus_sel_zero = 'h1 ; 

// ------------------------
//     FSTATUS Update
// ------------------------
`ifdef PITON_LAGARTO_TILE         
assign fstatus_valid_d = ~bad_prediction ? freq_i.valid & noc_req_ack_i : 1'b0 ;  
assign fstatus_d.infly = freq_i.valid & noc_req_ack_i;
`else
assign fstatus_valid_d = ~bad_prediction ? freq_i.valid : 1'b0 ;  
assign fstatus_d.infly = freq_i.valid    ;
`endif // PITON_LAGARTO_TILE

assign fstatus_d.paddr    = freq_i.paddr    ; 
assign fstatus_d.id       = freq_i.id       ; 
assign fstatus_d.prefetch = freq_i.prefetch ;  

// ------------------------
//     FSTATUS Control
// ------------------------
for (genvar i = 0; i < FSTATUS_SIZE; i++) begin : fstatus_ctrl
    // all request to L2 are saved
    `ifdef PITON_LAGARTO_TILE         
    assign fstatus_req[i] = freq_i.valid & noc_req_ack_i ? fstatus_sel_oh[i] : '0 ; 
    `else
    assign fstatus_req[i] = freq_i.valid ? fstatus_sel_oh[i] : '0 ; 
    `endif // PITON_LAGARTO_TILE
    
    // A fill request has been completed
    assign fresp_ready[i] = fill_mem_done_i & fstatus_q[i].id == fill_mem_id_i & fstatus_q[i].infly &~ fstatus_q[i].prefetch ; 
    
    // A prefetch request has been completed
    assign prefet_ready[i] = fresp_pref_i.valid & fstatus_q[i].id == fresp_pref_i.id & fstatus_q[i].infly &  fstatus_q[i].prefetch ;
    
    // Validate predictions
    assign prefetch_infly[i]    = fstatus_q[i].prefetch & fstatus_q[i].infly & fstatus_valid_q[i]    ;
    assign prefetch_is_infly[i] = fstatus_q[i].prefetch & alloc_verify_paddr_i == fstatus_q[i].paddr ;

    //Modify the valid bit in case of a bad prediction
    assign fstatus_modify[i] = bad_prediction & prefetch_infly[i] ;    
    
    assign fstatus_bussy[i] = fstatus_valid_q[i] | fstatus_q[i].infly ;
    assign clean_fsts[i]    = prefet_ready[i] | fresp_ready[i] ;
    assign miss_is_infly[i] = fstatus_q[i].infly & alloc_verify_paddr_i == fstatus_q[i].paddr & fstatus_valid_q[i];
end
// ------------------------

// prefetch request to L2
`ifdef PITON_LAGARTO_TILE         
assign prefetch_req_o.paddr = last_req_paddr_q + PFETCH_OFF ;
assign prefetch_req_o.valid = ~&fstatus_bussy & ((freq_i.valid & fill_ack_i)| datablock_required_q) ;
assign prefetch_req_o.valid_grant = pref_valid_q &~ noc_req_ack_i ;
`else
assign prefetch_req_o.valid = ~&fstatus_bussy & (freq_i.valid | datablock_required_q) ;
assign prefetch_req_o.paddr = freq_i.valid ? freq_i.paddr + PFETCH_OFF : last_req_paddr_q + PFETCH_OFF ;
`endif // PITON_LAGARTO_TILE
assign req_id_sel_o = fstatus_free ? '0 : fstatus_sel ;

// Prefetched Verification
// The requested paddr is not allocated in the tmp buffer by a prefetch request.
// and the request is not infly
assign buf0_paddr_match      = alloc_verify_valid_i & (alloc_verify_paddr_i == tmp_dblock_paddr_q[0]) ; 
assign buf1_paddr_match      = alloc_verify_valid_i & (alloc_verify_paddr_i == tmp_dblock_paddr_q[0]) ; 
assign req_isnt_prefetched_o = ~|{buf0_paddr_match,buf1_paddr_match}    ; // Both signals indicates 
assign req_isnt_infly_o      = alloc_verify_valid_i & (~|miss_is_infly) ; 

// Detection of bad predictions. We have a valid check before sending the request to L2 and 
// we have at least one in-flight prefetch but the paddr is different.
assign bad_prediction = alloc_verify_valid_i & (|prefetch_infly) & (~|prefetch_is_infly);

// Deliver memory-block prefeched mechanism
// We deliver the datablock prefeched to cache memory
//assign datablock_required = alloc_verify_valid_i & (buf0_paddr_match | (|miss_is_infly)); // good prefetch
assign datablock_required ='0 ; // TODO: tmp 
assign dblock0_required = alloc_verify_valid_i & (buf0_paddr_match | (|miss_is_infly)); // good prefetch
assign dblock1_required = alloc_verify_valid_i & (buf1_paddr_match | (|miss_is_infly)); // good prefetch
assign datablock_del_done = prefetch_mblock_rsp_o.valid & (&cnt_chunk_q) ; //TODO: hardcode to 4 for lowrisc

assign prefetch_mblock_rsp_o.valid = datablock_required_q & tmp_dblock_valid_q[cnt_chunk_q];
assign prefetch_mblock_rsp_o.data  = tmp_dblock_q[cnt_chunk_q][0];
assign prefetch_mblock_rsp_o.beat  = cnt_chunk_q;
assign prefetch_mblock_rsp_o.id    = '0 ; // not important

// used in stage 4
assign fstatus_o = fstatus_q ;

//---------------------------------
// Availability and Metadata Search
//---------------------------------

// find a free fstatus register
icache_tzc #(
    .ARRAY_SIZE ( FSTATUS_SIZE ),
    .array_t    ( nfstatus_t   ),
    .idx_t      ( idxfstatus_t )
) _tzc_req_ (
    .in_i    ( ~fstatus_bussy ),
    .sel_o   ( fstatus_sel    ),
    .empty_o ( fstatus_free   )
);

// find a free datablock register
icache_tzc #(
    .ARRAY_SIZE ( N_TMP_DBLOCK ),
    .array_t    ( ndblock_t    ),
    .idx_t      ( idxdblock_t  )
) tzc_req (
    .in_i           ( ~tmp_dblock_valid_q ),
    .sel_o          ( dblock_sel   ),
    .empty_o        ( )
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

//---------------------------------------------------------
// CONTROL OF INTERNAL REGISTERS
//---------------------------------------------------------

assign dblock0_flush = (req_isnt_prefetched_o & req_isnt_infly_o) | datablock_del_done;     
assign dblock1_flush = (req_isnt_prefetched_o & req_isnt_infly_o) | datablock_del_done;     

// The prefetch should be valid to be saved in temporary registers. 
// The prefetch is not valid in bad predictions.
for (genvar k = 0; k < N_TMP_DBLOCK; k++) 
    assign dblock_set[k] = fresp_pref_i.valid & fstatus_valid_q[fresp_pref_i.id] & dblock_sel == k ;

//---------------------------------------------------------
// INTERNAL REGISTERS
//---------------------------------------------------------
// reg_ff_sr #(data_type_t) name (clock,rstn,set,clear,d,q);

// We keep track of the last request made in the L2 cache.
`ifdef PITON_LAGARTO_TILE         
    reg_ff_sr #(paddr_t) last_req_paddr_reg (clk_i, rstn_i, 
        freq_i.valid & noc_req_ack_i, // set  
        1'b0, // clear
        freq_i.paddr, last_req_paddr_q
    );
    reg_ff_sr #(logic) pref_valid_reg (clk_i, rstn_i, 
        req_grant_i, // set
        pref_valid_q & noc_req_ack_i, // clear 
        prefetch_req_o.valid, pref_valid_q 
    );
`else
    reg_ff_sr #(paddr_t) last_req_paddr_reg (clk_i, rstn_i, 
        freq_i.valid, // set
        1'b0, // clear
        freq_i.paddr, last_req_paddr_q
    );
`endif // PITON_LAGARTO_TILE

// We keep track of each delivered chunk.
reg_ff_sr #(cnt_chunk_t) cnt_chunk_reg (clk_i, rstn_i, 
    prefetch_mblock_rsp_o.valid, // set 
    datablock_del_done, // clear 
    cnt_chunk_q+1'b1, cnt_chunk_q
);

reg_ff_sr #(logic) required_reg(clk_i, rstn_i, 
    datablock_required, // set
    datablock_del_done, // clear
    datablock_required, datablock_required_q
);

// FSTATUS registers
for (genvar i = 0; i < FSTATUS_SIZE; i++) begin 
    reg_ff_sr #(freq_status_t) fstatus_reg ( clk_i, rstn_i, 
        fstatus_req[i] , // set 
        clean_fsts[i]  , // clear
        fstatus_d, fstatus_q[i]
    );
    reg_ff_sr #(logic) fstatus_valid_reg ( clk_i, rstn_i ,  
        fstatus_req[i] | fstatus_modify[i] , // set 
        clean_fsts[i] , // clear
        fstatus_valid_d, fstatus_valid_q[i] 
    );
end

// temp memory blocks prefeched
for (genvar k=0; k<N_TMP_DBLOCK; k++) begin
    // paddr 
    reg_ff_sr #(paddr_t) dblock_paddr_reg ( clk_i, rstn_i, 
        dblock_set[k] , //set
        1'b0          , // clear
        fstatus_q[prefet_sel].paddr, tmp_dblock_paddr_q[k]
    );
    // memory block  
    reg_ff_sr #(cline_t) dblock_reg (clk_i, rstn_i, 
        dblock_set[k], // set
        dblock0_flush, // clear
        fresp_pref_i.data, tmp_dblock_q[k]
    );
    // valid bit
    reg_ff_sr #(logic) dblock_valid_reg (clk_i, rstn_i, 
        dblock_set[k] , // set 
        dblock0_flush , // clear
        dblock_set[k], tmp_dblock_valid_q[k]
    );
end


// MONITOR
always_ff @(negedge clk_i) begin
    if (rstn_i) begin
        if( &fstatus_bussy & req_isnt_prefetched_o & req_isnt_infly_o ) begin
            $display("%0t Error PREF0: Invalid request - all fstatus are bussy",$time);
        end
    end
end

endmodule
