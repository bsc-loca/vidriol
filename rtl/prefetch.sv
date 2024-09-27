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
    input  logic        fresp_valid             , // Added for 2pref in fly
    input  logic        fill_mem_done_i         , // a memory block has been loaded in the memory
    input  logic        fill_mem_id_i           , // id of the memory block loaded in memory
    input  logic        freq_gnt_to_prefetch_i  ,
    input  logic        pfreq_gnt_to_prefetch_i ,
    input  logic        bad_prediction_i        ,
    input  logic        pfreq_is_in_tmp_i       ,
    input  logic        req_isnt_prefetched_i   ,
    input  logic[N_TMP_DBLOCK_IDX+1:0 ] tmp_reg_available_i, // Number of temporary registers available

    output idxfstatus_t prefet_sel_o            ,
    input  logic        tmp_full_i              ,
    output logic        dreq_in_tmp_reg_o       , //Check if a petition is in the temporal registers
    output logic        dreq_infly_o            , //Check if a petition is infly
    output logic        fstatus_free_o          ,
    output logic        req_isnt_infly_o        ,
    output preq_t       prefetch_req_o          ,
    output idxfstatus_t req_id_sel_o            ,
    output logic        prefetch_became_dmiss_o ,
    output logic        fstatus_sel_ok_o        ,
    output nfstatus_t   prefetch_infly_o        ,
    output nfstatus_t   address_infly_o         ,
    output logic[FSTATUS_SIZE_IDX+1:0] num_pref_in_flight_o,
    output freq_status_t [FSTATUS_SIZE-1:0] fstatus_o,
    output logic         [FSTATUS_SIZE-1:0] fstatus_valid_o,
    output logic         [FSTATUS_SIZE-1:0] fstatus_prefetch_o
);

freq_status_t [FSTATUS_SIZE-1:0] fstatus_q          ;
logic         [FSTATUS_SIZE-1:0] fstatus_prefetch_q ;
logic          fstatus_prefetch_d ;
paddr_t       [N_TMP_DBLOCK-1:0] tmp_dblock_paddr_q ;

logic fstatus_free         ;
logic fill_req_valid       ;
logic fstatus_valid_d      ;

`ifdef PITON_LAGARTO_TILE         
logic pref_valid_q ;
`endif // PITON_LAGARTO_TILE

idxdblock_t     dblock_sel            ;
idxdblock_t     dblock_sel_hit        ;
ndblock_t       dblock_clear          ;
ndblock_t       dblock_hit            ;
ndblock_t       dblock_set            ;
ndblock_t       dblock_saving_dreq    ;
ndblock_t       tmp_dblock_valid_q    ; 
datablock_t     tmp_dblock_q          ;
paddr_t         last_req_paddr_q      ;
idxfstatus_t    fstatus_sel           ;
freq_status_t   fstatus_d             ;
nfstatus_t      fstatus_busy          ;
nfstatus_t      fstatus_req           ;
nfstatus_t      fstatus_modify        ;
nfstatus_t      fstatus_sel_oh        ;
nfstatus_t      fstatus_sel_zero      ;
nfstatus_t      fresp_ready           ;
nfstatus_t      prefet_ready          ;
nfstatus_t      address_infly         ; // typo, infly -> in_flight
nfstatus_t      prefetch_infly        ;
nfstatus_t      clean_fsts            ;
nfstatus_t      miss_is_infly         ;
nfstatus_t      fstatus_valid_q       ;
idxfstatus_t    prefet_sel            ;
cnt_chunk_t     cnt_chunk_q           ;
// Logic in case our 2nd prefetch is requested before the dreq of the same block address by the core
// Might drive us to an error if that request happens to close to the answer from L2
nfstatus_t req_is_being_prefetched  ; // If the miss request is being prefetched then we have to change the fstatus to normal miss instead of prefetch
nfstatus_t req_is_in_fstatus        ; // To check if the request is already in the fstatus   
nfstatus_t dmiss_is_in_fstatus      ;
idxfstatus_t req_id_sel_d, req_id_sel_q;
logic   prefetch_val_grant_q;
logic   enable_dblock_set;
logic   pfreq_is_in_mem,pfreq_is_infly;
logic   clean_fstatus_q;
logic   dmiss_requested_atleast_once;
logic[FSTATUS_SIZE_IDX+1:0]     allocation_available_tmp_reg;//How to properly select the bigger number between N_TMP_DBLOCK_IDX and FSTATUS_SIZE_IDX 

// TODO change te prefetch value (logic arleady implemented)

assign fstatus_free_o = fstatus_free;

assign fstatus_sel_zero = 'h1 ; 

assign dreq_infly_o         = |dmiss_is_in_fstatus & alloc_verify_valid_i   ; //== '1 if a petition is infly

// ------------------------
//     FSTATUS Update
// ------------------------

`ifdef PITON_LAGARTO_TILE         
assign fstatus_valid_d = ~bad_prediction_i ? freq_i.valid : 1'b0  ;
assign fstatus_d.infly = freq_i.valid                           ;
`else
assign fstatus_valid_d = ~bad_prediction_i ? freq_i.valid : 1'b0  ;  
assign fstatus_d.infly = freq_i.valid                           ;
`endif // PITON_LAGARTO_TILE

assign fstatus_d.paddr    = freq_i.paddr    ; 
assign fstatus_d.id       = freq_i.id       ; 
assign fstatus_prefetch_d = |req_is_being_prefetched ? '0 : freq_i.prefetch ; // A DMISS is already in prefetch

assign prefetch_became_dmiss_o = |req_is_being_prefetched;

// ------------------------
//     FSTATUS Control
// ------------------------
for (genvar i = 0; i < FSTATUS_SIZE; i++) begin : fstatus_ctrl

    // Check if the requested paddr is already being prefetched
    assign req_is_being_prefetched[i] = (alloc_verify_paddr_i == fstatus_q[i].paddr & fstatus_valid_q[i] & 
    fstatus_q[i].infly /*& fstatus_prefetch_q[i]*/ & alloc_verify_valid_i );

    assign req_is_in_fstatus[i] = ((alloc_verify_paddr_i == fstatus_q[i].paddr | prefetch_req_o.paddr == fstatus_q[i].paddr) 
                                    & fstatus_valid_q[i] & fstatus_q[i].infly); // TODO: Analizar> Comprobaciones de etapa3 activar si alloc_verify_valid
    assign dmiss_is_in_fstatus[i] = ((alloc_verify_paddr_i == fstatus_q[i].paddr) & fstatus_valid_q[i] & fstatus_q[i].infly) & alloc_verify_valid_i; //anadir alloc_verify_valid

   // all request to L2 are saved
    `ifdef PITON_LAGARTO_TILE         
    assign fstatus_req[i] = freq_i.valid & noc_req_ack_i & ((~|req_is_in_fstatus) | freq_i.prefetch) &~ fstatus_free ? fstatus_sel_oh[i] : '0 ; //Necesitamos comprobar que no se haya guardado ya en el fstatus
    `else
    assign fstatus_req[i] = freq_i.valid ? fstatus_sel_oh[i] : '0 ; 
    `endif // PITON_LAGARTO_TILE
    
    // A fill request has been completed
    assign fresp_ready[i] = fill_mem_done_i & fstatus_q[i].id == fill_mem_id_i & fstatus_q[i].infly &~ fstatus_prefetch_q[i] ; 
    
    // A prefetch request has been completed
    assign prefet_ready[i] = fresp_pref_i.valid & fstatus_q[i].id == fresp_pref_i.id & fstatus_q[i].infly &  fstatus_prefetch_q[i] ;
    
    // Validate predictions
    assign prefetch_infly[i]    = fstatus_prefetch_q[i] & fstatus_q[i].infly & fstatus_valid_q[i]    ;
    assign address_infly[i]     = alloc_verify_valid_i & fstatus_q[i].infly    & alloc_verify_paddr_i == fstatus_q[i].paddr ; //Changed prefetch_is_infly -> address_infly (no fstatus_prefetch_q[i] check and fstatus_q[i].inlfy added)

    //Modify the valid bit in case of a bad prediction
    assign fstatus_modify[i] = bad_prediction_i & prefetch_infly[i] ;
    assign fstatus_busy[i]  = fstatus_valid_q[i] | fstatus_q[i].infly ;
    assign clean_fsts[i]     = prefet_ready[i] | fresp_ready[i];
    assign miss_is_infly[i]  = fstatus_q[i].infly & alloc_verify_paddr_i == fstatus_q[i].paddr & fstatus_valid_q[i];
end
// ------------------------

logic allocatable_prefetch_valid;
assign allocatable_prefetch_valid = (allocation_available_tmp_reg > N_TMP_DBLOCK) ? '0 : allocation_available_tmp_reg > 0 ;

// prefetch request to L2
`ifdef PITON_LAGARTO_TILE         
assign prefetch_req_o.paddr = last_req_paddr_q + PFETCH_OFF ;
assign prefetch_req_o.valid = ~&fstatus_busy & dmiss_requested_atleast_once &~ tmp_full_i  & allocatable_prefetch_valid &~ pfreq_is_in_tmp_i;//& ((freq_i.valid & fill_ack_i) | fresp_valid)
// &~ (alloc_verify_paddr_i == prefetch_req_o.paddr); // Indica cuando el noc ha enviado/tratado la freq del miss
assign prefetch_req_o.valid_grant = pref_valid_q ;
`else
assign prefetch_req_o.valid = ~&fstatus_busy & freq_i.valid ;
assign prefetch_req_o.paddr = freq_i.valid ? freq_i.paddr + PFETCH_OFF : last_req_paddr_q + PFETCH_OFF ; // TODO cambiar aumentar solo el idx, el tag se mantiene
`endif // PITON_LAGARTO_TILE

//We MUST evaluate this signal only when DMISS (alloc_verify_valid_i)
assign fstatus_sel_ok_o = ~|fstatus_free ? ~fstatus_q[req_id_sel_q].infly : '0 ;//& alloc_verify_valid_i;// == '1 if the fstatus pointed by the req_id_sel_q is the correct one

assign req_id_sel_o = req_id_sel_d;
assign req_id_sel_d = fstatus_free ? '0 : fstatus_sel ;

assign req_isnt_infly_o      = alloc_verify_valid_i & (~|miss_is_infly) ; 


assign prefetch_infly_o = prefetch_infly;
assign address_infly_o  = address_infly ;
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
    .ARRAY_SIZE ( FSTATUS_SIZE ),
    .array_t    ( nfstatus_t   ),
    .idx_t      ( idxfstatus_t )
) _tzc_free_fstatus_ (
    .in_i    ( ~fstatus_busy ),
    .sel_o   ( fstatus_sel    ),
    .empty_o ( fstatus_free   )
);

// find metadata of the prefetch request
icache_tzc #(
    .ARRAY_SIZE ( FSTATUS_SIZE ),
    .array_t    ( nfstatus_t   ),
    .idx_t      ( idxfstatus_t )
) _tzc_prefetch_ (
    .in_i           ( prefet_ready  ),
    .sel_o          ( prefet_sel    ),
    .empty_o        ( )
);

// translate to Onehot
always_comb begin
   fstatus_sel_oh = '0;
   fstatus_sel_oh[req_id_sel_q] = 1'b1; // Changed fstatus_sel -> req_id_sel_q
end

//---------------------------------------------------------
// INTERNAL REGISTERS
//---------------------------------------------------------
// reg_ff_sr #(data_type_t) name (clock,rstn,set,clear,d,q);
logic freq_i_valid_q;

reg_ff_d #(logic) freq_i_valid (clk_i, rstn_i, freq_i.valid, freq_i_valid_q);

reg_ff_sr #(idxfstatus_t) id_sel (clk_i, rstn_i,
    noc_req_ack_i | freq_i_valid_q | clean_fstatus_q, //set // Changed, before it was freq_i.valid (1 cycle before) but seems to be ISA-test friendly logic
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
        pref_valid_q,// & noc_req_ack_i, // clear 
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
for (genvar i = 0; i < FSTATUS_SIZE; i++) begin 
    reg_ff_sr #(freq_status_t) fstatus_reg ( clk_i, rstn_i, 
        fstatus_req[i] , // set 
        clean_fsts[i]  , // clear
        fstatus_d, fstatus_q[i]
    );
    reg_ff_sr #(logic) fstatus_prefetch_reg ( clk_i, rstn_i, //TODO check logic on when to change the prefetch value
        fstatus_req[i] | req_is_being_prefetched[i], // set TODO check if its ok igual anadir el fstatus modify?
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
        alloc_verify_valid_i , // set 
        '0, // clear
        alloc_verify_valid_i, dmiss_requested_atleast_once );
reg_ff_d #(logic) clean_fstatus(clk_i, rstn_i, |clean_fsts,clean_fstatus_q); //TODO: en optimizacion - mover registros temp a 1a etapa y coger datos de 4a etapa

assign allocation_available_tmp_reg = tmp_reg_available_i - num_pref_in_flight_o;

logic aux;
assign aux = (allocation_available_tmp_reg > 0);

// Bit counter
always_comb begin
    num_pref_in_flight_o = '0;
    foreach(fstatus_valid_q[i]) begin
        num_pref_in_flight_o += fstatus_valid_q[i] & fstatus_prefetch_q[i];
    end
end

// MONITOR
always_ff @(negedge clk_i) begin
    if (rstn_i) begin
        if( &fstatus_busy & req_isnt_prefetched_i & req_isnt_infly_o ) begin
            $display("%0t Error PREF0: Invalid request - all fstatus are busy",$time);
        end
    end
end

endmodule
