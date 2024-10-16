/* -----------------------------------------------
 * Project Name   : HPIC
 * File           : tmp_reg.sv
 * Organization   : Barcelona Supercomputing Center
 * Author(s)      : Joaquín Borràs Sarsa. 
 * Email(s)       : joaquim.borras@bsc.es
 * References     : 
 * -----------------------------------------------
 * Revision History
 *  Revision   | Author    | Commit | Description
 *  ******     | Joaquín B.|        | 
 * -----------------------------------------------
 */


module tmp_reg
import drac_icache_pkg::*;
#(
    parameter int unsigned P_N_TMP_DBLOCK     = drac_icache_pkg::N_TMP_DBLOCK     ,
    parameter int unsigned P_N_TMP_DBLOCK_IDX = drac_icache_pkg::N_TMP_DBLOCK_IDX ,
    parameter int unsigned P_FSTATUS_SIZE     = drac_icache_pkg::FSTATUS_SIZE
)
(
    input  logic                              clk_i                   ,  
    input  logic                              rstn_i                  ,
    input  frsp_t                             fresp_pref_i            , // block prefetched 
    input  logic                              alloc_verify_valid_i    , // verify if the request has been prefetched
    input  paddr_t                            alloc_verify_paddr_i    ,
    input  nfstatus_t                         prefetch_in_flight_i    ,
    input  nfstatus_t                         address_in_flight_i     ,
    input  preq_t                             prefetch_req_i          ,
    input  idxfstatus_t                       prefet_sel_i            ,
    input  logic         [P_FSTATUS_SIZE-1:0] fstatus_valid_i,
    input  freq_status_t [P_FSTATUS_SIZE-1:0] fstatus_i,
    input  logic                              flush_i                 ,
    input  logic                              invalidation_valid_i    ,
    input  paddr_t                            invalidation_paddr_i    ,
    input  logic                              dmiss_stage4_fresp_stage3_i,

    output logic                              tmp_full_o              ,
    output logic                              req_isnt_prefetched_o   ,
    output logic                              bad_prediction_o        ,
    output logic                              pfreq_is_in_tmp_o       ,
    output logic                              dreq_saving_in_tmp_o    ,
    output logic [P_N_TMP_DBLOCK_IDX+1:0]     tmp_reg_available_o     ,
    output frsp_t                             prefetch_mblock_rsp_o   
);
idxdblock_t     dblock_sel            ;
idxdblock_t     dblock_sel_hit        ;
ndblock_t       dblock_clear          ;
ndblock_t       dblock_hit            ;
ndblock_t       dblock_set            ;
ndblock_t       tmp_dblock_valid_q    ; 
datablock_t     tmp_dblock_q          ;
logic           dreq_saving_in_tmp,bad_prediction    ;
ndblock_t       pfreq_is_in_tmp_gen   ;
paddr_t       [P_N_TMP_DBLOCK-1:0] tmp_dblock_paddr_q ;
ndblock_t       dblock_invalid        ;
logic           input_dblock_invalid  ;
logic           enable_dblock_set     ;         
logic           tmp_hit               ;

assign tmp_hit = |dblock_hit | dreq_saving_in_tmp;
assign bad_prediction_o = bad_prediction;
// Detection of bad predictions. We have a valid check before sending the request to L2 and 
// we have at least one in-flight prefetch but the paddr is different.
//assign aux_bp = alloc_verify_valid_i & (~dreq_in_flight_o &~ dreq_in_tmp_reg_o &~ dreq_saving_in_tmp);
//si tenemos un DMISS que no esta en tmp ni en fstatus
assign bad_prediction = (alloc_verify_valid_i) & (~|address_in_flight_i)  & (~tmp_hit);

assign dreq_saving_in_tmp = alloc_verify_paddr_i == fstatus_i[fresp_pref_i.id].paddr & fresp_pref_i.valid 
                           & fstatus_valid_i[fresp_pref_i.id] & alloc_verify_valid_i;

//Check if a petition is being saved in the temporal registers
assign dreq_saving_in_tmp_o = dreq_saving_in_tmp;
assign req_isnt_prefetched_o = ~|dblock_hit     ;

assign pfreq_is_in_tmp_o = |pfreq_is_in_tmp_gen;
//---------------------------------
// Memory Block Delivery 
//---------------------------------

// We deliver the prefetched datablock to the cache.
assign prefetch_mblock_rsp_o.valid   = |dblock_hit | dreq_saving_in_tmp; 
assign prefetch_mblock_rsp_o.data    = dreq_saving_in_tmp_o ? fresp_pref_i.data : tmp_dblock_q[dblock_sel_hit];  
assign prefetch_mblock_rsp_o.beat    = '0; 
assign prefetch_mblock_rsp_o.id      = '0; 
assign prefetch_mblock_rsp_o.noc_ack ='0; 
assign tmp_full_o = &tmp_dblock_valid_q;

// find a free datablock register
icache_tzc #(
    .P_ARRAY_SIZE ( P_N_TMP_DBLOCK ),
    .array_t    ( ndblock_t    ),
    .idx_t      ( idxdblock_t  )
) _tzc_free_dblock_ (
    .in_i           ( ~tmp_dblock_valid_q ),
    .sel_o          ( dblock_sel   ),
    .empty_o        ( )
);

// find the tmp dblock selector in a hit case
icache_tzc #(
    .P_ARRAY_SIZE ( P_N_TMP_DBLOCK ),
    .array_t    ( ndblock_t    ),
    .idx_t      ( idxdblock_t  )
) _tzc_dblock_hit_ (
    .in_i           ( dblock_hit       ),
    .sel_o          ( dblock_sel_hit   ),
    .empty_o        ( )
);

// Check if the block that is being saved is being invalidated
assign input_dblock_invalid = enable_dblock_set & invalidation_valid_i & invalidation_paddr_i == fstatus_i[prefet_sel_i].paddr; 

assign enable_dblock_set = fresp_pref_i.valid & fstatus_valid_i[fresp_pref_i.id] & ~dreq_saving_in_tmp &~ dmiss_stage4_fresp_stage3_i;
// The prefetch should be valid to be saved in temporary registers. 
// The prefetch is not valid in bad predictions.
for (genvar k = 0; k < P_N_TMP_DBLOCK; k++) begin
    //Check for invalidations of the prefetched blocks
    // TODO the address might be in a wrong format as the invalidation address is delivered in different format than the saved. The conversion is done on top_icache_dos.sv
    assign dblock_invalid[k] = invalidation_valid_i & invalidation_paddr_i == tmp_dblock_paddr_q[k] & tmp_dblock_valid_q[k];

    assign dblock_hit[k] = alloc_verify_valid_i & alloc_verify_paddr_i == tmp_dblock_paddr_q[k] & tmp_dblock_valid_q[k];
    assign pfreq_is_in_tmp_gen[k] = prefetch_req_i.paddr == tmp_dblock_paddr_q[k] & tmp_dblock_valid_q[k];

    // TODO check for a circular dependency/recurrency, as we use enable_dblock_set in input_dblock_invalid (beforehand)
    assign dblock_set[k] = enable_dblock_set & dblock_sel == k & ~input_dblock_invalid; 
    assign dblock_clear[k] = dblock_hit[k] | bad_prediction | flush_i | dblock_invalid[k];
end  

// temp memory blocks prefeched
for (genvar k=0; k<P_N_TMP_DBLOCK; k++) begin

    // paddr 
    reg_ff_sr #(paddr_t) dblock_paddr_reg ( clk_i, rstn_i, 
        dblock_set[k]   , //set
        dblock_clear[k] , // clear
        fstatus_i[prefet_sel_i].paddr, tmp_dblock_paddr_q[k]
    );

    // memory block  
    reg_ff_sr #(cline_t) dblock_reg (clk_i, rstn_i, 
        dblock_set[k]   , // set
        dblock_clear[k] , // clear
        fresp_pref_i.data, tmp_dblock_q[k]
    );

    // valid bit
    reg_ff_sr #(logic) dblock_valid_reg (clk_i, rstn_i, 
        dblock_set[k]   , // set 
        dblock_clear[k] , // clear
        dblock_set[k], tmp_dblock_valid_q[k]
    );

end

logic[P_N_TMP_DBLOCK_IDX+1:0] allocated_registers;
assign tmp_reg_available_o = P_N_TMP_DBLOCK - allocated_registers;

always_comb begin
    allocated_registers = '0;
    foreach(tmp_dblock_valid_q[i]) begin
        allocated_registers += tmp_dblock_valid_q[i];
    end
end

endmodule
