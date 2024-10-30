/* -----------------------------------------------
 * Project Name   : CincoRanch (2nd tapeout)
 * File           : prefetch_buffer.sv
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

    //ToDo Implement invalidation

module prefetch_buffer
import drac_icache_pkg::*;
#(
    parameter int unsigned P_PB_ASSOCIATIVITY       = 2                                 ,
    parameter int unsigned P_PB_ASSOCIATIVITY_IDX   = $clog2(P_PB_ASSOCIATIVITY)        ,
    parameter int unsigned P_WAY_WIDTH              = drac_icache_pkg::WAY_WIDTH        ,
    parameter int unsigned P_N_PB_DBLOCK            = drac_icache_pkg::N_TMP_DBLOCK     ,
    parameter int unsigned P_WAY_DEPTH              = P_N_PB_DBLOCK/P_PB_ASSOCIATIVITY  ,
    parameter int unsigned P_FSTATUS_SIZE           = drac_icache_pkg::FSTATUS_SIZE     ,
    parameter type         p_pb_cline_t             = logic[(drac_icache_pkg::cline_t * P_PB_ASSOCIATIVITY)-1:0]
)
(
    input   logic                               clk_i                       ,  
    input   logic                               rstn_i                      ,
    input   logic                               flush_i                     ,

    // Reading Interface
    input   logic                               dreq_i_valid                ,
    input   paddr_t                             dreq_i_paddr                ,

    // Writing Interface.
    input   idxfstatus_t                        write_fresp_fstatus_idx_i   ,
    input   frsp_t                              write_pref_fresp_i          ,

    output  p_pb_cline_t                          pb_data_o                   ,

    output  logic [P_PB_ASSOCIATIVITY_IDX+1:0]  tmp_reg_available_o         ,
    output  logic                               tmp_full_o                  
);

icache_replace_unit pb_replace_unit(
    .clk_i              (clk_i  ),
    .rstn_i             (rstn_i ),
    .lfsr_valid_i       (),
    .cache_wr_ena_i     (),
    .way_valid_bits_i   (),
    .cmp_en_q           (),
    .data_way_req_o     ()
);

// ToDo change sram to output the proper size of pb_cline
data_sram #(
    .P_ASSOCIATIVITY    (P_PB_ASSOCIATIVITY ),
    .P_WAY_WIDTH        (P_WAY_WIDTH        ),
    .P_WAY_DEPTH        (P_WAY_DEPTH        )
) pb_data_sram(
    .clk_i  (clk_i  ),
    .rstn_i (rstn_i ),
    .we_i   (),
    .data_i (),
    .addr_i (),
    .data_o ()
);

endmodule