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
    //import drac_icache_pkg::*;
#(
    parameter int unsigned  P_N_TMP_DBLOCK      = drac_icache_pkg::N_TMP_DBLOCK     ,
    parameter int unsigned  P_N_TMP_DBLOCK_IDX  = drac_icache_pkg::N_TMP_DBLOCK_IDX ,
    parameter int unsigned  P_FSTATUS_SIZE      = drac_icache_pkg::FSTATUS_SIZE     ,
    parameter int unsigned  P_FSTATUS_SIZE_IDX  = $clog2(P_FSTATUS_SIZE)            ,
    parameter int unsigned  P_WAY_WIDTH         = drac_icache_pkg::WAY_WIDTH        ,
    parameter type          p_paddr_t           = logic                             , 
    parameter type          p_nfstatus_t        = logic[P_FSTATUS_SIZE-1:0]         ,
    parameter type          p_preq_t            = logic                             ,
    parameter type          p_frsp_t            = logic                             ,
    parameter type          p_idxfstatus_t      = logic[P_FSTATUS_SIZE_IDX-1:0]     ,
    parameter type          p_freq_status_t     = logic                             ,
    parameter type          p_ndblock_t         = logic[P_N_TMP_DBLOCK-1:0]         ,
    parameter type          p_idxdblock_t       = logic[P_N_TMP_DBLOCK_IDX-1:0]     ,
    parameter type          p_datablock_t       = logic[P_N_TMP_DBLOCK-1:0][P_WAY_WIDTH-1:0],
    parameter type          p_cline_t           = logic[P_WAY_WIDTH-1:0]            
)
(
    input  logic                                clk_i                       ,  
    input  logic                                rstn_i                      ,
    input  logic                                flush_i                     ,

    output logic [P_N_TMP_DBLOCK_IDX+1:0]       tmp_reg_available_o         ,
    output logic                                tmp_full_o                  ,

    // Matching Interface for Bypass.
    input  logic                                match_enable_i              ,
    input  p_paddr_t                            match_paddr_i               ,
    input  p_nfstatus_t                         match_addr_in_flight_i      ,
    input  logic                                match_inv_i                 ,
    input  p_paddr_t                            match_inv_paddr_i           ,
    output logic                                match_saving_o              ,
    output logic                                match_available_n_o         ,
    output logic                                match_bad_prediction_o      ,
    output p_frsp_t                             match_block_o               ,

    // Matching Interface for Prefetch.
    input  p_preq_t                             match_pref_req_i            ,
    output logic                                match_pref_o                ,

    // Writing Interface. 
    input  p_frsp_t                             write_fresp_i               ,
    input  p_idxfstatus_t                         write_fresp_fstatus_idx_i           ,

    // FStatus Interface.
    input  logic         [P_FSTATUS_SIZE-1:0]   fstatus_valid_i             ,
    input  p_freq_status_t [P_FSTATUS_SIZE-1:0]   fstatus_i                   ,
    
    // Miscellaneous Signal.
    input  logic                                dmiss_stage4_fresp_stage3_i
);

p_idxdblock_t     dblock_sel            ;
p_idxdblock_t     dblock_sel_hit        ;
p_ndblock_t       dblock_clear          ;
p_ndblock_t       dblock_hit            ;
p_ndblock_t       dblock_set            ;
p_ndblock_t       tmp_dblock_valid_q    ; 
p_datablock_t     tmp_dblock_q          ;
logic           dreq_saving_in_tmp,bad_prediction    ;
p_ndblock_t       pfreq_is_in_tmp_gen   ;
p_paddr_t       [P_N_TMP_DBLOCK-1:0] tmp_dblock_paddr_q ;
p_ndblock_t       dblock_invalid        ;
logic           input_dblock_invalid  ;
logic           enable_dblock_set     ;         
logic           tmp_hit               ;

assign tmp_hit = |dblock_hit | dreq_saving_in_tmp;
assign match_bad_prediction_o = bad_prediction;

// Detection of bad predictions. We have a valid check before sending the request to L2 and 
// we have at least one in-flight prefetch but the paddr is different.
assign bad_prediction = (match_enable_i) & (~|match_addr_in_flight_i)  & (~tmp_hit);

assign dreq_saving_in_tmp = match_paddr_i == fstatus_i[write_fresp_i.id].paddr & write_fresp_i.valid 
                           & fstatus_valid_i[write_fresp_i.id] & match_enable_i;

//Check if a petition is being saved in the temporal registers
assign match_saving_o = dreq_saving_in_tmp;
assign match_available_n_o = ~|dblock_hit     ;

assign match_pref_o = |pfreq_is_in_tmp_gen;
//---------------------------------
// Memory Block Delivery 
//---------------------------------

// We deliver the prefetched datablock to the cache.
assign match_block_o.valid   = |dblock_hit | dreq_saving_in_tmp; 
assign match_block_o.data    = dreq_saving_in_tmp ? write_fresp_i.data : tmp_dblock_q[dblock_sel_hit];  
assign match_block_o.beat    = '0; 
assign match_block_o.id      = '0; 
assign match_block_o.noc_ack ='0; 
assign tmp_full_o            = &tmp_dblock_valid_q;

// Find a free datablock register
icache_tzc #(
    .P_ARRAY_SIZE ( P_N_TMP_DBLOCK ),
    .p_array_t    ( p_ndblock_t    ),
    .p_idx_t      ( p_idxdblock_t  )
) _tzc_free_dblock_ (
    .in_i           ( ~tmp_dblock_valid_q ),
    .sel_o          ( dblock_sel   ),
    .empty_o        ( )
);

// Find the tmp dblock selector in a hit case
icache_tzc #(
    .P_ARRAY_SIZE ( P_N_TMP_DBLOCK ),
    .p_array_t    ( p_ndblock_t    ),
    .p_idx_t      ( p_idxdblock_t  )
) _tzc_dblock_hit_ (
    .in_i           ( dblock_hit       ),
    .sel_o          ( dblock_sel_hit   ),
    .empty_o        ( )
);

// Check if the block that is being saved is being invalidated
assign input_dblock_invalid = enable_dblock_set & match_inv_i & match_inv_paddr_i == fstatus_i[write_fresp_fstatus_idx_i].paddr; 

assign enable_dblock_set = write_fresp_i.valid & fstatus_valid_i[write_fresp_i.id] & ~dreq_saving_in_tmp &~ dmiss_stage4_fresp_stage3_i;

// The prefetch should be valid to be saved in temporary registers. 
// The prefetch is not valid in bad predictions.
for (genvar k = 0; k < P_N_TMP_DBLOCK; k++) begin
    //Check for invalidations of the prefetched blocks
    assign dblock_invalid[k] = match_inv_i & match_inv_paddr_i == tmp_dblock_paddr_q[k] & tmp_dblock_valid_q[k];

    assign dblock_hit[k] = match_enable_i & match_paddr_i == tmp_dblock_paddr_q[k] & tmp_dblock_valid_q[k];
    assign pfreq_is_in_tmp_gen[k] = match_pref_req_i.paddr == tmp_dblock_paddr_q[k] & tmp_dblock_valid_q[k];

    assign dblock_set[k] = enable_dblock_set & dblock_sel == k & ~input_dblock_invalid; 
    assign dblock_clear[k] = dblock_hit[k] | bad_prediction | flush_i | dblock_invalid[k];
end  

for (genvar k=0; k<P_N_TMP_DBLOCK; k++) begin
    // paddr 
    reg_ff_sr #(p_paddr_t) dblock_paddr_reg ( clk_i, rstn_i, 
        dblock_set[k]   , //set
        dblock_clear[k] , // clear
        fstatus_i[write_fresp_fstatus_idx_i].paddr, tmp_dblock_paddr_q[k]
    );

    // memory block  
    reg_ff_sr #(p_cline_t) dblock_reg (clk_i, rstn_i, 
        dblock_set[k]   , // set
        dblock_clear[k] , // clear
        write_fresp_i.data, tmp_dblock_q[k]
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
