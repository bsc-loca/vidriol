/* -----------------------------------------------
 * Project Name   : DRAC
 * File           : icache_ff.sv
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


module icache_ff(
    input   logic     clk_i                   ,
    input   logic     rstn_i                  ,
    input   idx_t     idx_d                   ,
    input   vpn_t     vpn_d                   ,
    input   tag_t     cline_tag_d             , 
    input   wayidx_t  way_to_replace_d        ,
    input   logic     cmp_enable_d            ,
    input   logic     flush_d                 ,
    input   logic     ifill_process_started_d ,
    input   logic     valid_ireq_d            ,
    input   logic     ireq_kill_d             ,
    input   tresp_i_t mmu_tresp_d             ,
    input   logic     cache_enable_d          ,
    output  logic     ireq_kill_q             ,                 
    output  logic     valid_ireq_q            ,
    output  logic     ifill_process_started_q ,
    output  logic     flush_q                 ,                           
    output  logic     cmp_enable_q            ,                          
    output  wayidx_t  way_to_replace_q        ,
    output  tresp_i_t mmu_tresp_q             ,
    output  tag_t     cline_tag_q             , 
    output  vpn_t     vpn_q                   ,
    output  idx_t     idx_q                   ,
    output  logic     cache_enable_q                          
);


always_ff @(posedge clk_i or negedge rstn_i) begin 
    if(!rstn_i) begin
        cache_enable_q          <= '0;
        cmp_enable_q            <= '0;
        vpn_q                   <= '0;
        idx_q                   <= '0;
        flush_q                 <= '0;
        cline_tag_q             <= '0; 
        way_to_replace_q        <= '0; 
        ifill_process_started_q <= '0; 
        mmu_tresp_q             <= '0;     
        valid_ireq_q            <= '0; 
        ireq_kill_q             <= '0; 
    end
    else begin
        cache_enable_q          <= cache_enable_d           ;
        cmp_enable_q            <= cmp_enable_d             ;
        vpn_q                   <= vpn_d                    ;
        idx_q                   <= idx_d                    ;
        flush_q                 <= flush_d                  ;
        cline_tag_q             <= cline_tag_d              ; 
        way_to_replace_q        <= way_to_replace_d         ; 
        ifill_process_started_q <= ifill_process_started_d  ; 
        valid_ireq_q            <= valid_ireq_d             ; 
        ireq_kill_q             <= ireq_kill_d              ; 
        mmu_tresp_q             <= mmu_tresp_d              ;     
    end
end

endmodule
