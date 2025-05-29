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
    #(
        parameter int unsigned  P_FSTATUS_SIZE      = instance_icache_pkg::FSTATUS_SIZE    ,
        parameter int unsigned  P_FSTATUS_SIZE_IDX  = $clog2(P_FSTATUS_SIZE)               ,
        parameter int unsigned  P_DEGREE            = instance_icache_pkg::DEGREE          ,
        parameter int unsigned  P_DEGREE_IDX        = $clog2(P_DEGREE)                     ,
        parameter int unsigned  P_N_PB_DBLOCK       = instance_icache_pkg::N_PB_DBLOCK     ,
        parameter int unsigned  P_N_PB_DBLOCK_IDX   = instance_icache_pkg::N_PB_DBLOCK_IDX ,
        parameter int unsigned  P_PFETCH_OFF        = drac_icache_pkg::PFETCH_OFF          ,
        parameter int unsigned  P_PADDR_SIZE        = drac_icache_pkg::PADDR_SIZE          ,
        parameter int unsigned  P_INDEX_END         = instance_icache_pkg::INDEX_END       ,
        parameter type          p_degree_t          = logic[P_DEGREE_IDX:0]                ,
        parameter type          p_freq_t            = logic                                ,
        parameter type          p_frsp_t            = logic                                ,
        parameter type          p_paddr_t           = logic                                ,
        parameter type          p_freq_status_t     = logic                                ,
        parameter type          p_nfstatus_t        = logic[P_FSTATUS_SIZE-1:0]            ,
        parameter type          p_idxfstatus_t      = logic[P_FSTATUS_SIZE_IDX-1:0]        ,
        parameter type          p_preq_t            = logic                                , 
        parameter type          p_tag_t             = logic
)
(
    input  logic                              clk_i                   ,  
    input  logic                              rstn_i                  ,
    
    // Data Request Interface.
    input  p_freq_t                           freq_i                  , 
    input  logic                              dreq_valid_i            , 
    input  p_paddr_t                          dreq_paddr_i            ,
    output logic                              dreq_in_flight_o        ,
    output logic                              dreq_in_flight_n_o      ,

    // Fstatus Interface.
    input  logic                              fstatus_comp_i          , 
    input  logic[P_FSTATUS_SIZE_IDX-1:0]      fstatus_comp_id_i       ,
    input  logic                              dreq_being_requested_i  , 
    output p_freq_status_t [P_FSTATUS_SIZE-1:0]fstatus_o              ,
    output logic         [P_FSTATUS_SIZE-1:0] fstatus_valid_o         ,
    output logic         [P_FSTATUS_SIZE-1:0] fstatus_prefetch_o      ,
    output logic                              fstatus_full_o          ,

    // Temporary Registers Interface.
    input  logic                              tmp_full_i              ,

    input  logic                              tmp_has_prefetch_i      ,
    input  logic                              tmp_has_dreq_n_i        ,
    input  logic                              tmp_bad_prediction_i    ,

    output p_nfstatus_t                       tmp_address_in_flight_o ,
    output p_idxfstatus_t                     tmp_prefetch_idx_o      ,

    // NOC Interface.
    input  p_frsp_t                           noc_fresp_i             ,
    input  logic                              noc_ack_i               ,

    // Prefetch Interface.
    input  logic                              prefetch_grant_i        ,
    output p_preq_t                           prefetch_req_o          ,   
    output p_idxfstatus_t                     prefetch_id_sel_o       ,
    
    // Miscellaneous.
    output logic                              s3_stall_o 
);

logic pfetch_enable;
assign pfetch_enable = 1'b0;
// `ifdef PREFETCH_ENABLE
// assign pfetch_enable = 1'b0; //TODO Change this so we can prefetch
// `else
// assign pfetch_enable = 1'b0;
// `endif //PREFETCH_ENABLE

p_freq_status_t [P_FSTATUS_SIZE-1:0] fstatus_q          ;
logic         [P_FSTATUS_SIZE_IDX+1:0] num_pref_in_flight;
logic         [P_FSTATUS_SIZE-1:0] fstatus_prefetch_q ;
logic          fstatus_prefetch_d ;

p_paddr_t       address_to_prefetch;
p_nfstatus_t    address_to_prefetch_in_flight;
logic           address_to_prefetch_within_page;

logic           stall_s3            ;
logic           replay_stall_s3     ;

logic           dreq_in_flight      ;
logic           dreq_valid  ;
p_paddr_t       dreq_paddr  ;

logic           stalled_alloc_valid ;
p_paddr_t       stalled_alloc_paddr ;

logic fstatus_free         ;
logic fstatus_valid_d      ;
         
logic pref_valid_q ;

p_paddr_t         last_req_paddr_q      ;
p_idxfstatus_t    fstatus_sel           ;
p_freq_status_t   fstatus_d             ;
p_nfstatus_t      fstatus_busy          ;
p_nfstatus_t      fstatus_req           ;
p_nfstatus_t      fstatus_modify        ;
p_nfstatus_t      fstatus_sel_oh        ;
p_nfstatus_t      fresp_ready           ;
p_nfstatus_t      prefetch_finished       ;
p_nfstatus_t      address_in_flight     ; 
p_nfstatus_t      prefetch_in_flight    ;
p_nfstatus_t      clean_fsts            ;
p_nfstatus_t      fstatus_valid_q       ;
p_idxfstatus_t    prefet_sel            ;

p_degree_t      requested_prefetches_within_stride_d, requested_prefetches_within_stride_q  ;
logic           max_requested_prefetches_stride     ;

// Logic in case our 2nd prefetch is requested before the dreq of the same block address by the core
// Might drive us to an error if that request happens to close to the answer from L2
p_nfstatus_t req_is_being_prefetched  ; // If the miss request is being prefetched then we have to change the fstatus to normal miss instead of prefetch
p_nfstatus_t req_is_in_fstatus        ; // To check if the request is already in the fstatus   
p_nfstatus_t dmiss_is_in_fstatus      ;
p_idxfstatus_t req_id_sel_d;


logic   dmiss_requested_atleast_once;

assign fstatus_full_o = fstatus_free;
assign fstatus_full_o = fstatus_free;

assign dreq_in_flight     = |dmiss_is_in_fstatus;
assign dreq_in_flight_o   = dreq_in_flight  & dreq_valid;
assign dreq_in_flight_n_o = ~dreq_in_flight & dreq_valid;

assign dreq_valid   =   replay_stall_s3 ? stalled_alloc_valid : dreq_valid_i ;
assign dreq_paddr   =   replay_stall_s3 ? stalled_alloc_paddr : dreq_paddr_i ;

// ------------------------
//     FSTATUS Update
// ------------------------
        
assign fstatus_valid_d      =   ~tmp_bad_prediction_i ? freq_i.valid : 1'b0     ;
assign fstatus_d.in_flight  =   freq_i.valid                                    ;
assign fstatus_d.paddr      =   freq_i.paddr                                    ; 
assign fstatus_d.id         =   freq_i.id                                       ; 

// A DMISS is already in flight as it has been prefetched. Neverhteless, it cannot be during another (prefetch) request, as it can cause it to 
assign fstatus_prefetch_d   =   (|req_is_being_prefetched) &~ stall_s3 ? '0 : freq_i.prefetch   ;

// A DMISS is already in flight as it has been prefetched. Neverhteless, it cannot be during another (prefetch) request, as it can cause it to 
assign fstatus_prefetch_d   =   (|req_is_being_prefetched) &~ stall_s3 ? '0 : freq_i.prefetch   ;

// Stall_s3 means a DMISS_paddr is being prefetched (so we need to change the sate on the fstatus_prefetch register from 1 to 0),
// but at the same time we are requesting a prefetch petition. What happens if the DMISS address is being requested? req_is_being_prefetched will be 0, but we need to consider it...
// Stall_s3 means a DMISS_paddr is being prefetched (so we need to change the sate on the fstatus_prefetch register from 1 to 0),
// but at the same time we are requesting a prefetch petition. What happens if the DMISS address is being requested? req_is_being_prefetched will be 0, but we need to consider it...
assign stall_s3 = (|req_is_being_prefetched) & freq_i.valid;
assign s3_stall_o = stall_s3;

// ------------------------
//     FSTATUS Control
// ------------------------
for (genvar i = 0; i < P_FSTATUS_SIZE; i++) begin : fstatus_ctrl
    // Check if the requested paddr is already being prefetched
    assign req_is_being_prefetched[i] = (dreq_paddr_i == fstatus_q[i].paddr & fstatus_valid_q[i] & 
    fstatus_q[i].in_flight & dreq_valid );

    assign req_is_in_fstatus[i] = (((dreq_paddr_i == fstatus_q[i].paddr) | (prefetch_req_o.paddr == fstatus_q[i].paddr)) & fstatus_valid_q[i] & fstatus_q[i].in_flight); 
    assign dmiss_is_in_fstatus[i] = ((dreq_paddr_i == fstatus_q[i].paddr) & fstatus_valid_q[i] & fstatus_q[i].in_flight);

    // all request to L2 are saved until they are responded (although being invalidated before that might happen)
    assign fstatus_req[i] = freq_i.valid & noc_ack_i /*& ((~|req_is_in_fstatus) | freq_i.prefetch)*/ &~ fstatus_free ? fstatus_sel_oh[i] : '0 ;
    
    // A fill request has been completed
    assign fresp_ready[i] = fstatus_comp_i & fstatus_q[i].id == fstatus_comp_id_i & fstatus_q[i].in_flight & (~fstatus_prefetch_q[i] | stalled_alloc_valid) ; 

    // A prefetch request has been completed
    assign prefetch_finished[i] = noc_fresp_i.valid & fstatus_q[i].id == noc_fresp_i.id & fstatus_q[i].in_flight &  fstatus_prefetch_q[i] ;

    // Validate predictions
    assign prefetch_in_flight[i]    = fstatus_prefetch_q[i] & fstatus_q[i].in_flight & fstatus_valid_q[i]    ;
    assign address_in_flight[i]     = dreq_valid & fstatus_q[i].in_flight    & dreq_paddr_i == fstatus_q[i].paddr ;

    assign address_to_prefetch_in_flight[i] = (address_to_prefetch == fstatus_q[i].paddr) & fstatus_valid_q[i];

    //Modify the valid bit in case of a bad prediction
    assign fstatus_modify[i] = tmp_bad_prediction_i & prefetch_in_flight[i] ;
    assign fstatus_busy[i]  = fstatus_valid_q[i] | fstatus_q[i].in_flight ;
    assign clean_fsts[i]     = prefetch_finished[i] | fresp_ready[i];
end
// ------------------------

// ------------------------
//     Prefetch Control
// ------------------------

assign requested_prefetches_within_stride_d = requested_prefetches_within_stride_q + {{P_DEGREE_IDX-1{1'b0}},1'b1};

// Prefetch request to L2
p_tag_t tag_addr_to_pref;
p_tag_t tag_last_req;
assign address_to_prefetch = last_req_paddr_q + P_PFETCH_OFF;
assign tag_addr_to_pref = address_to_prefetch[P_PADDR_SIZE-1:P_INDEX_END];
assign tag_last_req = last_req_paddr_q[P_PADDR_SIZE-1:P_INDEX_END];
assign address_to_prefetch_within_page = (tag_addr_to_pref == tag_last_req);
assign prefetch_req_o.paddr =  ((~|address_to_prefetch_in_flight) & pfetch_enable) ? address_to_prefetch : '0 ;
assign prefetch_req_o.valid = pfetch_enable & (~&fstatus_busy & dmiss_requested_atleast_once &~ tmp_full_i  &~ tmp_has_prefetch_i &~ (|address_to_prefetch_in_flight) & address_to_prefetch_within_page &~ max_requested_prefetches_stride);
assign prefetch_req_o.valid_grant =  pfetch_enable & pref_valid_q ;

assign prefetch_id_sel_o = req_id_sel_d;
assign req_id_sel_d = fstatus_free ? '0 : fstatus_sel ;



assign tmp_address_in_flight_o  = address_in_flight ;
assign tmp_prefetch_idx_o     = prefet_sel    ;

// Used in stage 4
assign fstatus_o            = fstatus_q         ;
assign fstatus_prefetch_o   = fstatus_prefetch_q;
assign fstatus_valid_o      = fstatus_valid_q   ;

//---------------------------------
// Availability and Metadata Search
//---------------------------------

// find a free fstatus register
icache_tzc #(
    .P_ARRAY_SIZE ( P_FSTATUS_SIZE ),
    .p_array_t    ( p_nfstatus_t   ),
    .p_idx_t      ( p_idxfstatus_t )
) _tzc_free_fstatus_ (
    .in_i    ( ~fstatus_busy  ),
    .sel_o   ( fstatus_sel    ),
    .empty_o ( fstatus_free   )
);

// find metadata of the prefetch request
icache_tzc #(
    .P_ARRAY_SIZE ( P_FSTATUS_SIZE ),
    .p_array_t    ( p_nfstatus_t   ),
    .p_idx_t      ( p_idxfstatus_t )
) _tzc_prefetch_ (
    .in_i           ( prefetch_finished  ),
    .sel_o          ( prefet_sel         ),
    .empty_o        ( )
);

// translate to Onehot
always_comb begin
   fstatus_sel_oh = '0;
   fstatus_sel_oh[freq_i.id] = 1'b1;
   fstatus_sel_oh[freq_i.id] = 1'b1;
end

//---------------------------------------------------------
// INTERNAL REGISTERS
//---------------------------------------------------------
// reg_ff_sr #(data_type_t) name (clock,rstn,set,clear,d,q);

// We keep track of the last request made in the L2 cache.
    reg_ff_sr #(p_paddr_t) last_req_paddr_reg (clk_i, rstn_i, 
        freq_i.valid & noc_ack_i, // set  
        1'b0, // clear
        freq_i.paddr, last_req_paddr_q
    );
    reg_ff_sr #(logic) pref_valid_reg (clk_i, rstn_i, 
       prefetch_grant_i, // set
        pref_valid_q, // clear 
        prefetch_req_o.valid, pref_valid_q 
    );

// FSTATUS registers
for (genvar i = 0; i < P_FSTATUS_SIZE; i++) begin: fstatus_blk
    reg_ff_sr #(p_freq_status_t) fstatus_reg ( clk_i, rstn_i, 
        fstatus_req[i] , // set 
        clean_fsts[i]  , // clear
        fstatus_d, fstatus_q[i]
    );
    reg_ff_sr #(logic) fstatus_prefetch_reg ( clk_i, rstn_i,
        fstatus_req[i] | req_is_being_prefetched[i], // set
        clean_fsts[i]  , // clear
        fstatus_prefetch_d &~ dreq_being_requested_i, fstatus_prefetch_q[i]
    );
    reg_ff_sr #(logic) fstatus_valid_reg ( clk_i, rstn_i ,  
        fstatus_req[i] | fstatus_modify[i] , // set 
        clean_fsts[i] , // clear
        fstatus_valid_d, fstatus_valid_q[i] 
    );
end

reg_ff_sr #(logic) dmiss_requested_atleast_once_rr(clk_i, rstn_i ,  
        dreq_valid , // set 
        '0, // clear
        dreq_valid, dmiss_requested_atleast_once );

reg_ff_d #(logic) stall_s3_reg (clk_i, rstn_i, stall_s3,replay_stall_s3);

reg_ff_sr #(logic) stall_s3_dreq_valid_reg(clk_i, rstn_i ,  
        stall_s3 , // set 
        ~stall_s3, // clear
        dreq_valid, stalled_alloc_valid );
reg_ff_sr #(p_paddr_t) stall_s3_dreq_paddr_reg(clk_i, rstn_i ,
        stall_s3 , // set 
        ~stall_s3, // clear
        dreq_paddr, stalled_alloc_paddr );

reg_ff_sr #(p_degree_t) stride_counter (clk_i, rstn_i,
        freq_i.valid & freq_i.prefetch, //set
        // TODO: if dreq_valid_i as clear, a FAIL_HIT_BAD_TRAP arised on rv64ui-p-addi.S!!
        freq_i.valid &~ freq_i.prefetch, //clear //ToDo: Revisit as it could also be dreq_valid_i or dreq_valid
        requested_prefetches_within_stride_d,requested_prefetches_within_stride_q );

assign  max_requested_prefetches_stride = (requested_prefetches_within_stride_q >= P_DEGREE);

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
        if( &fstatus_busy & tmp_has_dreq_n_i & req_isnt_in_flight_o ) begin
            $display("%0t Error PREF0: Invalid request - all fstatus are busy",$time);
        end
        if( aux_multiple_dmiss_in_flight ) begin
            $display("%0t Error FSTATUS: Multiple DMISS requests in flight",$time);
        end
        if( aux_prefetch_outside_page ) begin
            $display("%0t Error PREF0: Prefetch outside the page",$time);
        end
        if( freq_i.valid & noc_ack_i & fstatus_free ) begin
            $display("%0t Error PREF0: freq sent without fstatus available",$time);
        end
    end
end
`endif

endmodule
