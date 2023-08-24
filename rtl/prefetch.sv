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
    input  freq_t       s3_freq_i               ,
`ifdef PITON_LAGARTO_TILE         
    input  logic        pfill_req_ack_i         , // the prefetch request has been accepted by the NoC
    input  logic        noc_ack_i               , // a request has been sent - from ctrl
    input  logic        req_grant_i             , // prefetch request accepted by ctrl 
`endif 
    input  logic        freq_done_valid_i       , // new request to L2 done
    input  paddr_t      freq_done_paddr_i       , // 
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
logic a_pref_is_infly      ;
logic prefetch_done        ;
logic fill_req_valid       ;
logic dblock0_flush        ;
logic datablock_required   ;
logic datablock_required_q ;
logic buf0_paddr_match     ; 
logic buf1_paddr_match     ;

`ifdef PITON_LAGARTO_TILE         
logic pref_valid_q ;
`endif // PITON_LAGARTO_TILE

ndblock_t       dblock_set            ;
ndblock_t       tmp_dblock_valid_q    ; 
datablock_t     tmp_dblock_q          ;
paddr_t         last_req_paddr_q      ;
idxfstatus_t    fstatus_sel           ;
freq_status_t   fstatus_d             ;
nfstatus_t      fstatus_bussy         ;
nfstatus_t      fstatus_req           ;
nfstatus_t      fstatus_sel_oh        ;
nfstatus_t      fstatus_sel_zero      ;
nfstatus_t      fresp_ready           ;
nfstatus_t      prefet_ready          ;
nfstatus_t      prefet_infly          ;
nfstatus_t      clean_fsts            ;
nfstatus_t      miss_is_infly         ;
idxfstatus_t    prefet_sel            ;
cnt_chunk_t     cnt_chunk_q           ;

assign fstatus_sel_zero = 'h1 ; 

// fstatus update
`ifdef PITON_LAGARTO_TILE         
    assign fstatus_d.valid = noc_ack_i ;  
    assign fstatus_d.infly = noc_ack_i ;
`else
    assign fstatus_d.valid = s3_freq_i.valid    ;  
    assign fstatus_d.infly = s3_freq_i.valid    ;
`endif // PITON_LAGARTO_TILE
assign fstatus_d.paddr    = s3_freq_i.paddr    ; 
assign fstatus_d.id       = s3_freq_i.id       ; 
assign fstatus_d.prefetch = s3_freq_i.prefetch ;  

// fstatus control
for (genvar i = 0; i < FSTATUS_SIZE; i++) begin : fstatus_ctrl
    assign fstatus_bussy[i] = fstatus_q[i].valid | fstatus_q[i].infly ;
`ifdef PITON_LAGARTO_TILE         
    assign fstatus_req[i]   = noc_ack_i ? fstatus_free ? fstatus_sel_zero[i] : fstatus_sel_oh[i] : '0 ; 
`else
    assign fstatus_req[i]   = s3_freq_i.valid ? fstatus_free ? fstatus_sel_zero[i] : fstatus_sel_oh[i] : '0 ; 
`endif // PITON_LAGARTO_TILE
    assign prefet_infly[i]  = fstatus_q[i].prefetch ;    
    assign fresp_ready[i]   = fill_mem_done_i & fstatus_q[i].id == fill_mem_id_i & fstatus_q[i].infly &~ fstatus_q[i].prefetch ; 
    assign prefet_ready[i]  = prefetch_done & fstatus_q[i].id == fresp_pref_i.id & fstatus_q[i].infly &  fstatus_q[i].prefetch ;
    assign clean_fsts[i]    = prefet_ready[i] | fresp_ready[i] ;
    assign miss_is_infly[i] = fstatus_q[i].infly & alloc_verify_paddr_i == fstatus_q[i].paddr ;
end

// prefetch request to L2
assign a_pref_is_infly      = |prefet_infly ;
assign req_id_sel_o         = fstatus_free ? '0 : fstatus_sel ;
`ifdef PITON_LAGARTO_TILE         
    assign prefetch_req_o.paddr = /*freq_done_valid_i & noc_ack_i ? freq_done_paddr_i + PFETCH_OFF :*/ last_req_paddr_q + PFETCH_OFF ;
    assign prefetch_req_o.valid = ~&fstatus_bussy & ((freq_done_valid_i & noc_ack_i)| datablock_required_q) ;
    assign prefetch_req_o.valid_grant = pref_valid_q &~ pfill_req_ack_i ;
`else
    assign prefetch_req_o.valid = ~&fstatus_bussy & (freq_done_valid_i | datablock_required_q) ;
    assign prefetch_req_o.paddr = freq_done_valid_i ? freq_done_paddr_i + PFETCH_OFF : last_req_paddr_q + PFETCH_OFF ;
`endif // PITON_LAGARTO_TILE

// The delivery of the prefeched memory block has finished.
assign prefetch_done = fresp_pref_i.valid & (&fresp_pref_i.beat);

// Prefetched Verification
// The requested paddr is not allocated in the tmp buffer by a prefetch request.
// and the request is not infly
assign buf0_paddr_match      = alloc_verify_valid_i & (alloc_verify_paddr_i == tmp_dblock_paddr_q[0]) ; 
assign buf1_paddr_match      = alloc_verify_valid_i & (alloc_verify_paddr_i == tmp_dblock_paddr_q[0]) ; 
assign req_isnt_prefetched_o = ~|{buf0_paddr_match,buf1_paddr_match}    ; // Both signals indicates 
assign req_isnt_infly_o      = alloc_verify_valid_i & (~|miss_is_infly) ; // a bad prefetch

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

// used in stage 4
assign fstatus_o = fstatus_q ;


//---------------------------------------------------------
// CONTROL OF INTERNAL REGISTERS

assign dblock0_flush = (req_isnt_prefetched_o & req_isnt_infly_o) | datablock_del_done;     
assign dblock1_flush = (req_isnt_prefetched_o & req_isnt_infly_o) | datablock_del_done;     

for (genvar k = 0; k < N_TMP_REG; k++) 
    assign dblock_set[k] = fresp_pref_i.valid & {fresp_pref_i.id,fresp_pref_i.beat} == k ;

//---------------------------------------------------------
// INTERNAL REGISTERS
// reg_ff_sr #(data_type_t) name (clock,rstn,set,clear,d,q);


// We keep track of the last request made in the L2 cache.
`ifdef PITON_LAGARTO_TILE         
    reg_ff_sr #(paddr_t) last_req_paddr_reg (clk_i, rstn_i, freq_done_valid_i & pfill_req_ack_i, 1'b0, freq_done_paddr_i, last_req_paddr_q);
    reg_ff_sr #(logic)   pref_valid_reg (clk_i, rstn_i, req_grant_i, pref_valid_q & pfill_req_ack_i, prefetch_req_o.valid, pref_valid_q );
`else
    reg_ff_sr #(paddr_t) last_req_paddr_reg (clk_i, rstn_i, freq_done_valid_i, 1'b0, freq_done_paddr_i, last_req_paddr_q);
`endif // PITON_LAGARTO_TILE

// We keep track of each delivered chunk.
reg_ff_sr #(cnt_chunk_t) cnt_chunk_reg (clk_i, rstn_i, prefetch_mblock_rsp_o.valid, datablock_del_done, cnt_chunk_q+1'b1, cnt_chunk_q);

reg_ff_sr #(logic) required_reg(clk_i, rstn_i, datablock_required, datablock_del_done, datablock_required, datablock_required_q);

for (genvar i = 0; i < FSTATUS_SIZE; i++) 
    reg_ff_sr #(freq_status_t) fstatus_reg (clk_i, rstn_i, fstatus_req[i], clean_fsts[i], fstatus_d, fstatus_q[i]);

// paddr of each saved block in tmp buffers.
for (genvar k=0; k<N_TMP_DBLOCK; k++) 
    reg_ff_sr #(paddr_t) dblock_paddr_reg (clk_i, rstn_i, prefetch_done & fresp_pref_i.id == k,1'b0,fstatus_q[prefet_sel].paddr, tmp_dblock_paddr_q[k]);

for (genvar i=0; i<N_TMP_REG; i++) begin 
        reg_ff_sr #(cline_t) dblock_reg (clk_i, rstn_i, dblock_set[i], dblock0_flush, fresp_pref_i.data, tmp_dblock_q[i]);
        reg_ff_sr #(logic) dblock_valid_reg (clk_i, rstn_i, dblock_set[i], dblock0_flush, dblock_set[i], tmp_dblock_valid_q[i]);
end

endmodule
