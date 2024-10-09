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
    #(
        parameter int unsigned fstatus_size         = drac_icache_pkg::FSTATUS_SIZE     ,
        parameter int unsigned fstatus_size_idx     = drac_icache_pkg::FSTATUS_SIZE_IDX ,
        parameter int unsigned n_tmp_dblock_idx     = drac_icache_pkg::N_TMP_DBLOCK_IDX ,
        parameter int unsigned pfetch_off           = drac_icache_pkg::PFETCH_OFF       
    )
(
    //Common interface
    input  logic        clk_i                   ,  
    input  logic        rstn_i                  ,
    
    //Fstatus interface
    input  freq_t       freq_i                  , // last fill request donei to L2
    input  logic        noc_req_ack_i           , // the prefetch request has been accepted by the NoC
<<<<<<< HEAD
    input  logic        req_grant_i             , // prefetch request accepted by ctrl
    input  logic        alloc_verify_valid_i    , // verify if the request has been prefetched
    input  paddr_t      alloc_verify_paddr_i    ,
    input  logic        fill_mem_done_i         , // a memory block has been loaded in the memory
    input  frsp_t       fresp_pref_i            , // block prefetched 
    input  logic[fstatus_size_idx-1:0]       fill_mem_id_i           , // id of the memory block loaded in memory
    input  logic        bad_prediction_i        ,
    
    output logic        dreq_in_flight_o        , //Check if a petition is in_flight
    output logic        fstatus_free_o          ,
    output logic        req_isnt_in_flight_o    ,
    output idxfstatus_t req_id_sel_o            ,
    output nfstatus_t   address_in_flight_o     ,
    output freq_status_t [fstatus_size-1:0] fstatus_o,
    output logic         [fstatus_size-1:0] fstatus_valid_o,
    output logic         [fstatus_size-1:0] fstatus_prefetch_o,
    output logic        s3_stall_o              ,

    //Prefetch interface
    input  logic        pfreq_is_in_tmp_i       ,
    input  logic[n_tmp_dblock_idx+1:0 ] tmp_reg_available_i, // Number of temporary registers available
    input  logic        tmp_full_i              ,
    input  logic        req_isnt_prefetched_i   ,
    
    output idxfstatus_t prefet_sel_o            ,
    output preq_t       prefetch_req_o           
);

freq_status_t [fstatus_size-1:0] fstatus_q          ;
logic         [fstatus_size_idx+1:0] num_pref_in_flight;
logic         [fstatus_size-1:0] fstatus_prefetch_q ;
logic          fstatus_prefetch_d ;

paddr_t         address_to_prefetch;
nfstatus_t      address_to_prefetch_in_flight;
logic           address_to_prefetch_within_page;

logic           stall_s3            ;
logic           replay_stall_s3     ;

logic           alloc_verify_valid  ;
paddr_t         alloc_verify_paddr  ;

logic           stalled_alloc_valid ;
paddr_t         stalled_alloc_paddr ;
=======
    input  logic        req_grant_i             , // prefetch request accepted by ctrl 
`endif 
    input  frsp_t       fresp_pref_i            , // block prefetched 
    input  logic        alloc_verify_valid_i    , // verify if the request has been prefetched
    input  paddr_t      alloc_verify_paddr_i    ,
    input  logic        fill_mem_done_i         , // a memory block has been loaded in the memory
    input  logic        fill_mem_id_i           , // id of the memory block loaded in memory
    input  logic        bad_prediction_i        ,
    input  logic        pfreq_is_in_tmp_i       ,
    input  logic[N_TMP_DBLOCK_IDX+1:0 ] tmp_reg_available_i, // Number of temporary registers available

    output idxfstatus_t prefet_sel_o            ,
    input  logic        tmp_full_i              ,
    input  logic        req_isnt_prefetched_i     ,
    output logic        dreq_in_flight_o        , //Check if a petition is in_flight
    output logic        fstatus_free_o          ,
    output logic        req_isnt_in_flight_o    ,
    output preq_t       prefetch_req_o          ,
    output idxfstatus_t req_id_sel_o            ,
    output nfstatus_t   prefetch_in_flight_o    ,
    output nfstatus_t   address_in_flight_o     ,
    output freq_status_t [FSTATUS_SIZE-1:0] fstatus_o,
    output logic         [FSTATUS_SIZE-1:0] fstatus_valid_o,
    output logic         [FSTATUS_SIZE-1:0] fstatus_prefetch_o
);

freq_status_t [FSTATUS_SIZE-1:0] fstatus_q          ;
logic         [FSTATUS_SIZE_IDX+1:0] num_pref_in_flight;
logic         [FSTATUS_SIZE-1:0] fstatus_prefetch_q ;
logic          fstatus_prefetch_d ;
>>>>>>> 0fe26d35e740b30030f20e21017b386eb9fc2b92

logic fstatus_free         ;
logic fstatus_valid_d      ;
         
logic pref_valid_q ;

paddr_t         last_req_paddr_q      ;
idxfstatus_t    fstatus_sel           ;
freq_status_t   fstatus_d             ;
nfstatus_t      fstatus_busy          ;
nfstatus_t      fstatus_req           ;
nfstatus_t      fstatus_modify        ;
nfstatus_t      fstatus_sel_oh        ;
nfstatus_t      fresp_ready           ;
<<<<<<< HEAD
nfstatus_t      prefet_finished          ;
=======
nfstatus_t      prefet_ready          ;
>>>>>>> 0fe26d35e740b30030f20e21017b386eb9fc2b92
nfstatus_t      address_in_flight     ; 
nfstatus_t      prefetch_in_flight    ;
nfstatus_t      clean_fsts            ;
nfstatus_t      miss_is_in_flight     ;
nfstatus_t      fstatus_valid_q       ;
idxfstatus_t    prefet_sel            ;

// Logic in case our 2nd prefetch is requested before the dreq of the same block address by the core
// Might drive us to an error if that request happens to close to the answer from L2
nfstatus_t req_is_being_prefetched  ; // If the miss request is being prefetched then we have to change the fstatus to normal miss instead of prefetch
nfstatus_t req_is_in_fstatus        ; // To check if the request is already in the fstatus   
nfstatus_t dmiss_is_in_fstatus      ;
idxfstatus_t req_id_sel_d, req_id_sel_q;

logic   clean_fstatus_q;
logic   dmiss_requested_atleast_once;
logic[fstatus_size_idx+1:0]     allocation_available_tmp_reg;//How to properly select the bigger number between n_tmp_dblock_idx and fstatus_size_idx 

assign fstatus_free_o = fstatus_free;

<<<<<<< HEAD
assign dreq_in_flight_o         = |dmiss_is_in_fstatus & alloc_verify_valid   ; //== '1 if a petition is in_flight

assign alloc_verify_valid   =   replay_stall_s3 ? stalled_alloc_valid : alloc_verify_valid_i ;
assign alloc_verify_paddr   =   replay_stall_s3 ? stalled_alloc_paddr : alloc_verify_paddr_i ;
=======
assign dreq_in_flight_o         = |dmiss_is_in_fstatus & alloc_verify_valid_i   ; //== '1 if a petition is in_flight
>>>>>>> 0fe26d35e740b30030f20e21017b386eb9fc2b92

// ------------------------
//     FSTATUS Update
// ------------------------
        
assign fstatus_valid_d      =   ~bad_prediction_i ? freq_i.valid : 1'b0         ;
assign fstatus_d.in_flight  =   freq_i.valid                                    ;
assign fstatus_d.paddr      =   freq_i.paddr                                    ; 
assign fstatus_d.id         =   freq_i.id                                       ; 
assign fstatus_prefetch_d   =   (|req_is_being_prefetched) &~ stall_s3 ? '0 : freq_i.prefetch   ; // A DMISS is already in flight as it has been prefetched. Neverhteless, it cannot be during another (prefetch) request, as it can cause it to 

<<<<<<< HEAD
//TODO Think: if stall_s3 == 1 means the DMISS address is being prefetched, so a corner case might be when the DMISS address is responded, what do we do?
//Stall_s3 means a DMISS_paddr is being prefetched (so we need to change the sate on the fstatus_prefetch register from 1 to 0), but at the same time we are requesting a prefetch petition (so we need to put a 1 on the fstatus_prefetch register, different one to DMISS addr tho), What happens if the DMISS address is being requested? req_is_being_prefetched will be 0, but we need to consider it...
assign stall_s3 = (|req_is_being_prefetched) & freq_i.valid;
assign s3_stall_o = stall_s3;

//ToDo remove auxiliar signals
logic aux_multiple_dmiss_in_flight;
nfstatus_t aux_dmiss_in_flight;
assign aux_multiple_dmiss_in_flight = ((|aux_dmiss_in_flight) > 1);

logic aux_prefetch_outside_page;
assign aux_prefetch_outside_page =  address_to_prefetch_within_page;
=======
`ifdef PITON_LAGARTO_TILE         
assign fstatus_valid_d = ~bad_prediction_i ? freq_i.valid : 1'b0  ;
assign fstatus_d.in_flight = freq_i.valid                           ;
`else
assign fstatus_valid_d = ~bad_prediction_i ? freq_i.valid : 1'b0  ;  
assign fstatus_d.in_flight = freq_i.valid                           ;
`endif // PITON_LAGARTO_TILE
>>>>>>> 0fe26d35e740b30030f20e21017b386eb9fc2b92


<<<<<<< HEAD

=======
>>>>>>> 0fe26d35e740b30030f20e21017b386eb9fc2b92
// ------------------------
//     FSTATUS Control
// ------------------------
for (genvar i = 0; i < fstatus_size; i++) begin : fstatus_ctrl
    //ToDo remove auxiliar signal
    assign aux_dmiss_in_flight[i] = (~fstatus_prefetch_q[i]) & fstatus_valid_q[i]; 

    // Check if the requested paddr is already being prefetched
    assign req_is_being_prefetched[i] = (alloc_verify_paddr_i == fstatus_q[i].paddr & fstatus_valid_q[i] & 
<<<<<<< HEAD
    fstatus_q[i].in_flight & alloc_verify_valid );

    assign req_is_in_fstatus[i] = (((alloc_verify_paddr_i == fstatus_q[i].paddr) | (prefetch_req_o.paddr == fstatus_q[i].paddr)) & fstatus_valid_q[i] & fstatus_q[i].in_flight); // It's important not to add the alloc_verify_valid as we also care if the prefetcher  
    assign dmiss_is_in_fstatus[i] = ((alloc_verify_paddr_i == fstatus_q[i].paddr) & fstatus_valid_q[i] & fstatus_q[i].in_flight) & alloc_verify_valid;


    // all request to L2 are saved       
    assign fstatus_req[i] = freq_i.valid & noc_req_ack_i & ((~|req_is_in_fstatus) | freq_i.prefetch) &~ fstatus_free ? fstatus_sel_oh[i] : '0 ;
    
    // A fill request has been completed
    assign fresp_ready[i] = fill_mem_done_i & fstatus_q[i].id == fill_mem_id_i & fstatus_q[i].in_flight & (~fstatus_prefetch_q[i] | stalled_alloc_valid) ; 
    
    // A prefetch request has been completed
    assign prefet_finished[i] = fresp_pref_i.valid & fstatus_q[i].id == fresp_pref_i.id & fstatus_q[i].in_flight &  fstatus_prefetch_q[i] ;
    
    // Validate predictions
    assign prefetch_in_flight[i]    = fstatus_prefetch_q[i] & fstatus_q[i].in_flight & fstatus_valid_q[i]    ;
    assign address_in_flight[i]     = alloc_verify_valid & fstatus_q[i].in_flight    & alloc_verify_paddr_i == fstatus_q[i].paddr ;

    assign address_to_prefetch_in_flight[i] = (address_to_prefetch == fstatus_q[i].paddr) & fstatus_valid_q[i];
=======
    fstatus_q[i].in_flight & alloc_verify_valid_i );

    assign req_is_in_fstatus[i] = ((alloc_verify_paddr_i == fstatus_q[i].paddr | prefetch_req_o.paddr == fstatus_q[i].paddr) 
                                    & fstatus_valid_q[i] & fstatus_q[i].in_flight); 
    assign dmiss_is_in_fstatus[i] = ((alloc_verify_paddr_i == fstatus_q[i].paddr) & fstatus_valid_q[i] & fstatus_q[i].in_flight) & alloc_verify_valid_i;

    // all request to L2 are saved
    `ifdef PITON_LAGARTO_TILE         
    assign fstatus_req[i] = freq_i.valid & noc_req_ack_i & ((~|req_is_in_fstatus) | freq_i.prefetch) &~ fstatus_free ? fstatus_sel_oh[i] : '0 ;
    `else
    assign fstatus_req[i] = freq_i.valid ? fstatus_sel_oh[i] : '0 ; 
    `endif // PITON_LAGARTO_TILE
    
    // A fill request has been completed
    assign fresp_ready[i] = fill_mem_done_i & fstatus_q[i].id == fill_mem_id_i & fstatus_q[i].in_flight &~ fstatus_prefetch_q[i] ; 
    
    // A prefetch request has been completed
    assign prefet_ready[i] = fresp_pref_i.valid & fstatus_q[i].id == fresp_pref_i.id & fstatus_q[i].in_flight &  fstatus_prefetch_q[i] ;
    
    // Validate predictions
    assign prefetch_in_flight[i]    = fstatus_prefetch_q[i] & fstatus_q[i].in_flight & fstatus_valid_q[i]    ;
    assign address_in_flight[i]     = alloc_verify_valid_i & fstatus_q[i].in_flight    & alloc_verify_paddr_i == fstatus_q[i].paddr ;
>>>>>>> 0fe26d35e740b30030f20e21017b386eb9fc2b92

    //Modify the valid bit in case of a bad prediction
    assign fstatus_modify[i] = bad_prediction_i & prefetch_in_flight[i] ;
    assign fstatus_busy[i]  = fstatus_valid_q[i] | fstatus_q[i].in_flight ;
<<<<<<< HEAD
    assign clean_fsts[i]     = prefet_finished[i] | fresp_ready[i];
=======
    assign clean_fsts[i]     = prefet_ready[i] | fresp_ready[i];
>>>>>>> 0fe26d35e740b30030f20e21017b386eb9fc2b92
    assign miss_is_in_flight[i]  = fstatus_q[i].in_flight & alloc_verify_paddr_i == fstatus_q[i].paddr & fstatus_valid_q[i];
end
// ------------------------

logic allocatable_prefetch_valid;
assign allocatable_prefetch_valid = (allocation_available_tmp_reg > N_TMP_DBLOCK) ? '0 : allocation_available_tmp_reg > 0 ;

<<<<<<< HEAD
// prefetch request to L2 
assign address_to_prefetch = last_req_paddr_q + pfetch_off;
tag_t tag_addr_to_pref;
assign tag_addr_to_pref = address_to_prefetch[VADDR_SIZE-1:INDEX_END];
tag_t tag_last_req;
assign tag_last_req = last_req_paddr_q[VADDR_SIZE-1:INDEX_END];
assign address_to_prefetch_within_page = (tag_addr_to_pref == tag_last_req);
assign prefetch_req_o.paddr = ~|address_to_prefetch_in_flight ? address_to_prefetch : '0 ;
assign prefetch_req_o.valid = ~&fstatus_busy & dmiss_requested_atleast_once &~ tmp_full_i  & allocatable_prefetch_valid &~ pfreq_is_in_tmp_i &~ (|address_to_prefetch_in_flight) & address_to_prefetch_within_page;
assign prefetch_req_o.valid_grant = pref_valid_q ;
=======
// prefetch request to L2
`ifdef PITON_LAGARTO_TILE         
assign prefetch_req_o.paddr = last_req_paddr_q + PFETCH_OFF ;
assign prefetch_req_o.valid = ~&fstatus_busy & dmiss_requested_atleast_once &~ tmp_full_i  & allocatable_prefetch_valid &~ pfreq_is_in_tmp_i;
assign prefetch_req_o.valid_grant = pref_valid_q ;
`else
assign prefetch_req_o.valid = ~&fstatus_busy & freq_i.valid ;
assign prefetch_req_o.paddr = freq_i.valid ? freq_i.paddr + PFETCH_OFF : last_req_paddr_q + PFETCH_OFF ;
`endif // PITON_LAGARTO_TILE
>>>>>>> 0fe26d35e740b30030f20e21017b386eb9fc2b92

assign req_id_sel_o = req_id_sel_d;
assign req_id_sel_d = fstatus_free ? '0 : fstatus_sel ;

<<<<<<< HEAD
assign req_isnt_in_flight_o      = alloc_verify_valid & (~|miss_is_in_flight) ; 
=======
assign req_isnt_in_flight_o      = alloc_verify_valid_i & (~|miss_is_in_flight) ; 
>>>>>>> 0fe26d35e740b30030f20e21017b386eb9fc2b92


assign prefetch_in_flight_o = prefetch_in_flight;
assign address_in_flight_o  = address_in_flight ;
assign prefet_sel_o     = prefet_sel    ;

// used in stage 4
assign fstatus_o            = fstatus_q         ;
assign fstatus_prefetch_o   = fstatus_prefetch_q;
assign fstatus_valid_o      = fstatus_valid_q   ;

//---------------------------------
// Availability and Metadata Search
//---------------------------------

// find a free fstatus register
icache_tzc #(
    .ARRAY_SIZE ( fstatus_size ),
    .array_t    ( nfstatus_t   ),
    .idx_t      ( idxfstatus_t )
) _tzc_free_fstatus_ (
    .in_i    ( ~fstatus_busy ),
    .sel_o   ( fstatus_sel    ),
    .empty_o ( fstatus_free   )
);

// find metadata of the prefetch request
icache_tzc #(
    .ARRAY_SIZE ( fstatus_size ),
    .array_t    ( nfstatus_t   ),
    .idx_t      ( idxfstatus_t )
) _tzc_prefetch_ (
    .in_i           ( prefet_finished  ),
    .sel_o          ( prefet_sel    ),
    .empty_o        ( )
);

// translate to Onehot
always_comb begin
   fstatus_sel_oh = '0;
   fstatus_sel_oh[freq_i.id] = 1'b1; // Changed fstatus_sel -> req_id_sel_q
end

//---------------------------------------------------------
// INTERNAL REGISTERS
//---------------------------------------------------------
// reg_ff_sr #(data_type_t) name (clock,rstn,set,clear,d,q);
logic freq_i_valid_q;

reg_ff_d #(logic) freq_i_valid (clk_i, rstn_i, freq_i.valid, freq_i_valid_q);

reg_ff_sr #(idxfstatus_t) id_sel (clk_i, rstn_i,
    noc_req_ack_i | freq_i_valid_q | clean_fstatus_q, 
    1'b0, //clear (never)
    req_id_sel_d ,req_id_sel_q);

// We keep track of the last request made in the L2 cache.
`ifdef PITON_LAGARTO_TILE         
    reg_ff_sr #(paddr_t) last_req_paddr_reg (clk_i, rstn_i, 
        freq_i.valid & noc_req_ack_i, // set  
        1'b0, // clear
        freq_i.paddr, last_req_paddr_q
    );
    reg_ff_sr #(logic) pref_valid_reg (clk_i, rstn_i, 
        req_grant_i, // set
        pref_valid_q, // clear 
        prefetch_req_o.valid, pref_valid_q 
    );
`else
    reg_ff_sr #(paddr_t) last_req_paddr_reg (clk_i, rstn_i, 
        freq_i.valid, // set
        1'b0, // clear
        freq_i.paddr, last_req_paddr_q
    );
`endif // PITON_LAGARTO_TILE

// FSTATUS registers
//Sacar el bit de prefetch
for (genvar i = 0; i < fstatus_size; i++) begin 
    reg_ff_sr #(freq_status_t) fstatus_reg ( clk_i, rstn_i, 
        fstatus_req[i] , // set 
        clean_fsts[i]  , // clear
        fstatus_d, fstatus_q[i]
    );
    reg_ff_sr #(logic) fstatus_prefetch_reg ( clk_i, rstn_i, //TODO check logic on when to change the prefetch value
        fstatus_req[i] | req_is_being_prefetched[i], // set
        clean_fsts[i]  , // clear
        fstatus_prefetch_d, fstatus_prefetch_q[i]
    );
    reg_ff_sr #(logic) fstatus_valid_reg ( clk_i, rstn_i ,  
        fstatus_req[i] | fstatus_modify[i] , // set 
        clean_fsts[i] , // clear
        fstatus_valid_d, fstatus_valid_q[i] 
    );
end

reg_ff_sr #(logic) dmiss_requested_atleast_once_rr(clk_i, rstn_i ,  
        alloc_verify_valid , // set 
        '0, // clear
<<<<<<< HEAD
        alloc_verify_valid, dmiss_requested_atleast_once );
reg_ff_d #(logic) clean_fstatus(clk_i, rstn_i, |clean_fsts,clean_fstatus_q); 

reg_ff_d #(logic) stall_s3_reg (clk_i, rstn_i, stall_s3,replay_stall_s3);

reg_ff_sr #(logic) stall_s3_alloc_verify_valid_reg(clk_i, rstn_i ,  
        stall_s3 , // set 
        ~stall_s3, // clear
        alloc_verify_valid, stalled_alloc_valid );
reg_ff_sr #(paddr_t) stall_s3_alloc_verify_paddr_reg(clk_i, rstn_i ,
        stall_s3 , // set 
        ~stall_s3, // clear
        alloc_verify_paddr, stalled_alloc_paddr );

assign allocation_available_tmp_reg = (tmp_reg_available_i - num_pref_in_flight);
=======
        alloc_verify_valid_i, dmiss_requested_atleast_once );
reg_ff_d #(logic) clean_fstatus(clk_i, rstn_i, |clean_fsts,clean_fstatus_q); 

assign allocation_available_tmp_reg = tmp_reg_available_i - num_pref_in_flight;
>>>>>>> 0fe26d35e740b30030f20e21017b386eb9fc2b92

// Bit counter
always_comb begin
    num_pref_in_flight = '0;
    foreach(fstatus_valid_q[i]) begin
        num_pref_in_flight += fstatus_valid_q[i] & fstatus_prefetch_q[i];
    end
end

`ifdef ICACHE_MONITOR
// MONITOR
always_ff @(negedge clk_i) begin
    if (rstn_i) begin
        if( &fstatus_busy & req_isnt_prefetched_i & req_isnt_in_flight_o ) begin
            $display("%0t Error PREF0: Invalid request - all fstatus are busy",$time);
        end
        if( aux_multiple_dmiss_in_flight ) begin
            $display("%0t Error FSTATUS: Multiple DMISS requests in flight",$time);
        end
        if( aux_prefetch_outside_page ) begin
            $display("%0t Error FSTATUS: Multiple DMISS requests in flight",$time);
        end
    end
end
`endif

endmodule
