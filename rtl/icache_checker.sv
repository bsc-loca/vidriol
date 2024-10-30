/* -----------------------------------------------
 * Project Name   : DRAC
 * File           : icache_checker.sv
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

import drac_icache_pkg::*;

module icache_checker
#(
    parameter int unsigned  P_BLOCKSIZE = drac_icache_pkg::BLOCK_SIZE
)
(
    input  tag_t            tag_i           , 
    input  nway_t           val_bit_i       ,
    input  rdtagport_t      rd_tag_i        ,
    input  rdclineport_t    rd_data_i       ,
    input  cline_t          bypass_data_i   ,
    input  logic[1:0]       fetch_idx_i     ,
    input  logic            req_valid_i     ,
    input  logic            bypass_enable_i ,
    output logic            hit_o           ,  
    output fetch_t          data_o                          
);

// How many fetches are there in a cache line?
localparam NUM_FETCHES = (BLOCK_SIZE*8)/FETCH_WIDTH;

wayidx_t  idx          ;
nway_t    cline_hit    ;  
fetch_t   rd_data_sel  ;
fetch_t   bp_data_sel  ;

// Parametric fetch size.
cline_t rd_sel_cline, rd_masked_cline;
cline_t bp_sel_cline, bp_masked_cline;

logic element_enable[NUM_FETCHES-1:0];


// tag comparison - mux to avoid Xs propagation
for (genvar i = 0; i < ASSOCIATIVITY; i++) begin:hit_sel 
    assign cline_hit[i] = (val_bit_i[i]) ? (rd_tag_i[i] == tag_i) : '0 ;
end

// find valid cache line
icache_tzc_idx #(
    .P_ASSOCIATIVITY     ( ASSOCIATIVITY     ) ,
    .P_ASSOCIATIVITY_IDX ( ASSOCIATIVITY_IDX ) ,
    .p_nway_t            ( nway_t            ) ,
    .p_wayidx_t          ( wayidx_t          )
) tzc_idx (
    .in_i  ( cline_hit ),
    .way_o ( idx       )
);

// hit in a cache line or line delivered
assign hit_o  = |cline_hit;
 
assign rd_sel_cline = rd_data_i[idx];
assign bp_sel_cline = bypass_data_i;

<<<<<<< Updated upstream
// Perform a parallel AND to only enable the data bits of the selected fetch.
for (genvar i = 0; i < NUM_FETCHES; i = i + 1) begin
    assign element_enable[i] = unsigned'(fetch_idx_i) == unsigned'(i);
    assign rd_masked_cline[FETCH_WIDTH*i+:FETCH_WIDTH] = rd_sel_cline[FETCH_WIDTH*i+:FETCH_WIDTH] & {FETCH_WIDTH{element_enable[i]}};
    assign bp_masked_cline[FETCH_WIDTH*i+:FETCH_WIDTH] = bp_sel_cline[FETCH_WIDTH*i+:FETCH_WIDTH] & {FETCH_WIDTH{element_enable[i]}};
end

// Perform an or of all the possible fetches, but it is guaranteed that only one can have values different than 0.
always_comb begin
    rd_data_sel = '0;
    bp_data_sel = '0;

    for (int unsigned i = 0; i < NUM_FETCHES; i = i + 1) begin
        rd_data_sel |= rd_masked_cline[FETCH_WIDTH*i+:FETCH_WIDTH];
        bp_data_sel |= bp_masked_cline[FETCH_WIDTH*i+:FETCH_WIDTH];
    end
end
=======
// assign rd_data_sel = fetch_idx_i[1]? (fetch_idx_i[0] ? rd_data_i[idx][511:384] : rd_data_i[idx][383:256]) : (fetch_idx_i[0] ? rd_data_i[idx][255:128] : rd_data_i[idx][127:0]) ;
// assign bp_data_sel = fetch_idx_i[1]? (fetch_idx_i[0] ? bypass_data_i[511:384]  : bypass_data_i[383:256])  : (fetch_idx_i[0] ? bypass_data_i[255:128]  : bypass_data_i[127:0])  ;

//This parametric fix works in simulation but it is likely unsynthesizable
// assign rd_data_sel = {rd_data_i[idx] >> (fetch_idx_i * FETCH_WIDTH)}[FETCH_WIDTH-1:0];
// assign bp_data_sel = {bypass_data_i  >> (fetch_idx_i * FETCH_WIDTH)}[FETCH_WIDTH-1:0];


// localparam NUM_FETCHES = (BLOCK_SIZE*8)/FETCH_WIDTH;
// cline_t rd_sel_cline, rd_masked_cline;
// cline_t bp_sel_cline, bp_masked_cline;
// assign rd_sel_cline = rd_data_i[idx];
// assign bp_sel_cline = bypass_data_i;
// logic element_enable[NUM_FETCHES-1:0];
// for (genvar i = 0; i < NUM_FETCHES; i = i + 1) begin
//     assign element_enable[i] = unsigned'(fetch_idx_i) == unsigned'(i);
//     assign rd_masked_cline[FETCH_WIDTH*i+:FETCH_WIDTH] = rd_sel_cline[FETCH_WIDTH*i+:FETCH_WIDTH] & {FETCH_WIDTH{element_enable[i]}};
//     assign bp_masked_cline[FETCH_WIDTH*i+:FETCH_WIDTH] = bp_sel_cline[FETCH_WIDTH*i+:FETCH_WIDTH] & {FETCH_WIDTH{element_enable[i]}};
// end
// always_comb begin
//     rd_data_sel = '0;
//     bp_data_sel = '0;
//     for (int unsigned i = 0; i < NUM_FETCHES; i = i + 1) begin
//         rd_data_sel |= rd_masked_cline[FETCH_WIDTH*i+:FETCH_WIDTH];
//         bp_data_sel |= bp_masked_cline[FETCH_WIDTH*i+:FETCH_WIDTH];
//     end
// end

localparam NUM_FETCHES = (BLOCK_SIZE*8)/FETCH_WIDTH;
logic[NUM_FETCHES-1:0][FETCH_WIDTH-1:0] rd_sel,bp_sel;
for(genvar i = 0; i < NUM_FETCHES; i++) begin
    assign rd_sel[i] = rd_data_i[idx][FETCH_WIDTH*i+:FETCH_WIDTH];
    assign bp_sel[i] = bypass_data_i[FETCH_WIDTH*i+:FETCH_WIDTH];
end
assign rd_data_sel = rd_sel[fetch_idx_i];
assign bp_data_sel = bp_sel[fetch_idx_i];
>>>>>>> Stashed changes

// Mux to avoid Xs propagation
assign data_o = (hit_o & req_valid_i) ? rd_data_sel : bypass_enable_i ? bp_data_sel : '0 ;
                                 
endmodule
